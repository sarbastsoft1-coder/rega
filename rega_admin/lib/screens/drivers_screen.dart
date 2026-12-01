import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/localization/app_strings.dart';
import '../core/services/media_pick_service.dart';
import '../core/services/open_url_io.dart' if (dart.library.html) '../core/services/open_url_web.dart';
import '../map/rega_standard_map.dart';
import '../widgets/admin_top_header.dart';
import '../widgets/bulk_delete_bar.dart';
import '../widgets/common_widgets.dart';
import '../widgets/temporary_password_dialog.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
import '../models/courier_models.dart';
export '../models/courier_models.dart';

part 'drivers/drivers_state_access.dart';
part 'drivers/drivers_ui_header.dart';
part 'drivers/drivers_ui_kpi.dart';
part 'drivers/drivers_ui_filters.dart';
part 'drivers/drivers_ui_map.dart';
part 'drivers/drivers_ui_table.dart';

class _PendingDocFile {
  final String name;
  final List<int> bytes;
  _PendingDocFile(this.name, this.bytes);
}

class DriversScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const DriversScreen({super.key, required this.api, required this.lang});

  @override
  State<DriversScreen> createState() => _DriversScreenState();
}

class _DriversScreenState extends State<DriversScreen> with _DriversScreenStateAccess, _DriversScreenUiHeader, _DriversScreenUiKpi, _DriversScreenUiFilters, _DriversScreenUiMap, _DriversScreenUiTable {
  final TextEditingController _searchCtrl = TextEditingController();
  final GlobalKey<RegaStandardMapState> _regaMapKey = GlobalKey();
  static const LatLng _driversMapCenter = LatLng(34.6295, 45.3159);

  int _currentPage = 1;
  String _selectedCity = 'all';
  String _selectedStatus = 'all';
  String _selectedDate = 'today';
  Timer? _refreshTimer;

  // Live KPI Metrics updated from PostgreSQL database
  String _totalDriversKPI = '٠';
  String _activeDriversKPI = '٠';
  String _inDeliveryKPI = '٠';
  String _pendingApprovalKPI = '٠';

  static String _toDigits(dynamic input) {
    final s = input.toString();
    if (RegaI18n.lang == 'en') return RegaI18n.toWesternDigits(s);
    const en = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const ku = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    var out = s;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(en[i], ku[i]);
    }
    return out;
  }

  List<CourierItem> _couriers = [];
  bool _selectionMode = false;
  final Set<int> _selectedIds = {};
  bool _bulkBusy = false;

  @override
  void initState() {
    super.initState();
    _loadFromBackend();
    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) => _loadFromBackend(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncDriversMapMarkers() async {}

  List<Marker> _buildDriversMapMarkers() {
    final markers = <Marker>[
      Marker(
        point: _driversMapCenter,
        width: 80,
        height: 34,
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            tx('کەلار'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    ];

    final active = _couriers
        .where((c) => c.status == 'active' || c.status == 'on_the_way');
    for (final c in active) {
      final isDelivery = c.status == 'on_the_way';
      markers.add(
        Marker(
          point: c.location,
          width: 106,
          height: 66,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tx(c.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDelivery
                      ? const Color(0xFFEA580C)
                      : const Color(0xFF16A34A),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.2),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                  ],
                ),
                child: const Icon(
                  Icons.two_wheeler_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return markers;
  }

  Future<void> _loadFromBackend({bool silent = false}) async {
    try {
      final backendList = await widget.api.getDrivers();
      if (!mounted) return;

      final List<CourierItem> merged = [];

      for (final item in backendList) {
        final m = item as Map<String, dynamic>;
        final u = m['user'] as Map<String, dynamic>? ?? {};
        final isOnline = m['is_online'] == true;
        final isVerified = m['is_verified'] == true;
        final motorType = m['motor_type']?.toString() ?? 'هۆندا';
        final plateNumber = m['plate_number']?.toString() ?? 'KLR-100';

        final rawDocs = m['documents'] as List<dynamic>? ?? [];
        final docs = rawDocs.map((d) {
          final dm = d as Map<String, dynamic>;
          return DriverDocItem(
            id: dm['id'] as int?,
            docType: dm['doc_type']?.toString() ?? '',
            documentNumber: dm['document_number']?.toString() ?? '',
            fileUrl: dm['file_url']?.toString(),
            status: dm['status']?.toString() ?? 'pending',
          );
        }).toList();

        merged.add(
          CourierItem(
            id: m['id'] as int? ?? (100 + merged.length),
            name: u['name']?.toString() ?? 'شۆفێری ڕێگا',
            phone: u['phone']?.toString() ?? '0750 000 0000',
            city: 'کەلار',
            status: isOnline ? 'active' : 'offline',
            todayOrders: (m['total_deliveries'] as num?)?.toInt() ?? 0,
            avatarUrl: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150',
            motorType: motorType,
            plateNumber: plateNumber,
            location: LatLng(
              (m['current_lat'] as num?)?.toDouble() ?? 34.6295,
              (m['current_lng'] as num?)?.toDouble() ?? 45.3159,
            ),
            isVerified: isVerified,
            isVehicleVerified: m['is_vehicle_verified'] == true,
            motorColor: m['motor_color']?.toString() ?? 'ڕەش و سەوز',
            modelYear: m['model_year']?.toString() ?? '2024',
            bloodType: m['blood_type']?.toString() ?? '',
            homePhone: m['home_phone']?.toString() ?? '',
            infoCardNumber: m['info_card_number']?.toString() ?? '',
            cashCollected: (m['cash_collected_hand'] as num?) ?? 0,
            walletBalance: (m['wallet_balance'] as num?) ?? 0,
            language: u['language']?.toString() ?? 'ku',
            isAccountActive: u['is_active'] != false,
            documents: docs,
          ),
        );
      }

      final totalCount = merged.length;
      final activeCount = merged.where((c) => c.status == 'active').length;
      final inDeliveryCount = merged.where((c) => c.status == 'on_the_way').length;
      final pendingCount = merged.where((c) => !c.isVerified).length;

      setState(() {
        _couriers = merged;
        _selectedIds.removeWhere((id) => !_couriers.any((c) => c.id == id));
        _totalDriversKPI = _toDigits(totalCount);
        _activeDriversKPI = _toDigits(activeCount);
        _inDeliveryKPI = _toDigits(inDeliveryCount);
        _pendingApprovalKPI = _toDigits(pendingCount);
      });
      _syncDriversMapMarkers();
    } catch (_) {
      // Keep last known list if refresh fails.
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(msg), style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: error ? RC.bg(Color(0xFFDC2626)) : RC.bg(Color(0xFF113E2E)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _confirmDeleteCourier(CourierItem c) async {
    final lang = widget.lang;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmCtx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(confirmCtx),
        contentPadding: AdminBreakpoints.dialogContentPadding(confirmCtx),
        title: Text(
          AppStrings.tr('confirm_delete_driver_title', lang),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: SingleChildScrollView(
          child: Text(AppStrings.tr('confirm_delete_driver_body', lang)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(confirmCtx, false),
            child: Text(AppStrings.tr('cancel', lang)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(confirmCtx, true),
            child: Text(
              AppStrings.tr('delete', lang),
              style: TextStyle(
                color: RC.fg(const Color(0xFFDC2626)),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.deleteDriver(c.id);
      _showSnack(AppStrings.tr('driver_deleted', lang));
      await _loadFromBackend();
    } catch (e) {
      _showSnack(e.toString(), error: true);
    }
  }

  Widget _courierActionBtn({
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
    double size = 28,
    double iconSize = 16,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AdminSurfaces.of(context).chipFill,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: iconSize, color: iconColor),
      ),
    );
  }

  List<int> get _filteredCourierIds =>
      _filteredCouriers.map((c) => c.id).toList();

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) _selectedIds.clear();
    });
  }

  void _clearSelection() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _selectAllFilteredCouriers() {
    setState(() => _selectedIds
      ..clear()
      ..addAll(_filteredCourierIds));
  }

  void _toggleCourierSelected(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkDeleteCouriers({required bool deleteAll}) async {
    final ids = deleteAll ? _filteredCourierIds : _selectedIds.toList();
    if (ids.isEmpty) return;
    final ok = await BulkDeleteActions.confirm(
      context: context,
      lang: widget.lang,
      count: ids.length,
      deleteAll: deleteAll,
    );
    if (!ok || !mounted) return;
    setState(() => _bulkBusy = true);
    final result = await BulkDeleteActions.run(
      ids: ids,
      deleteOne: widget.api.deleteDriver,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _selectedIds.clear();
    });
    _showSnack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _loadFromBackend();
  }

  List<CourierItem> get _filteredCouriers {
    final query = _searchCtrl.text.trim().toLowerCase();
    return _couriers.where((c) {
      if (query.isNotEmpty) {
        final matchName = c.name.toLowerCase().contains(query);
        final matchPhone = c.phone.replaceAll(' ', '').contains(query.replaceAll(' ', ''));
        final matchCity = c.city.toLowerCase().contains(query);
        if (!matchName && !matchPhone && !matchCity) return false;
      }
      if (_selectedCity != 'all' && c.city != _selectedCity) return false;
      if (_selectedStatus == 'active' && c.status != 'active') return false;
      if (_selectedStatus == 'on_the_way' && c.status != 'on_the_way') return false;
      if (_selectedStatus == 'offline' && c.status != 'offline') return false;
      return true;
    }).toList();
  }

  String _docTypeLabel(String docType) {
    switch (docType) {
      case 'info_card':
        return 'کارتی زانیاری';
      case 'national_id':
        return 'کارتی نیشتیمانی';
      case 'driver_license':
        return 'مۆڵەتی شۆفێری ماتۆڕسکیل';
      case 'vehicle_registration':
        return 'بەڵگەی خاوەندارییەتی ماتۆڕ (ساڵانە)';
      default:
        return docType;
    }
  }

  DriverDocItem _findDoc(List<DriverDocItem> docs, String type) {
    return docs.firstWhere(
      (d) => d.docType == type,
      orElse: () => DriverDocItem(docType: type),
    );
  }

  bool _isPdfNameOrUrl(String? value) {
    if (value == null || value.isEmpty) return false;
    final lower = value.toLowerCase();
    return lower.contains('.pdf') || lower.endsWith('pdf');
  }

  bool _isImageNameOrUrl(String? value) {
    if (value == null || value.isEmpty) return false;
    final lower = value.toLowerCase();
    return lower.contains('.jpg') ||
        lower.contains('.jpeg') ||
        lower.contains('.png') ||
        lower.contains('.webp') ||
        lower.contains('.gif');
  }

  String _fileDisplayName(String? pendingName, String? url) {
    if (pendingName != null && pendingName.isNotEmpty) return pendingName;
    if (url == null || url.isEmpty) return 'هیچ فایلێک هەڵنەبژێردراوە';
    final cleaned = url.split('?').first;
    final parts = cleaned.split('/');
    return parts.isNotEmpty ? parts.last : cleaned;
  }

  void _openMediaUrl(String? url) {
    final resolved = widget.api.resolveMediaUrl(url);
    if (resolved.isEmpty) {
      _showSnack('هیچ فایلێک بۆ کردنەوە نییە', error: true);
      return;
    }
    try {
      openExternalUrl(resolved);
    } catch (_) {
      _showSnack('نەتوانرا فایل بکرێتەوە', error: true);
    }
  }

  void _previewDocumentFile({
    required String title,
    String? url,
    List<int>? pendingBytes,
    String? pendingName,
  }) {
    final isPdf = _isPdfNameOrUrl(pendingName) ||
        (_isPdfNameOrUrl(url) && (pendingBytes == null || pendingBytes.isEmpty));
    final hasPendingImage = pendingBytes != null &&
        pendingBytes.isNotEmpty &&
        !_isPdfNameOrUrl(pendingName);
    final resolved = widget.api.resolveMediaUrl(url);

    if (isPdf && !hasPendingImage) {
      if (pendingBytes != null && pendingBytes.isNotEmpty) {
        _showSnack('PDF هەڵبژێردراوە — دوای پاشەکەوتکردن دەتوانیت بیبینیت');
        return;
      }
      _openMediaUrl(resolved);
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 720),
            maxHeight: AdminBreakpoints.dialogMaxHeight(ctx, fraction: 0.90),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tx(title),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                    if (resolved.isNotEmpty)
                      IconButton(
                        tooltip: tx('کردنەوە لە تابێکی نوێ'),
                        onPressed: () => _openMediaUrl(resolved),
                        icon: const Icon(Icons.open_in_new_rounded),
                      ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: hasPendingImage
                        ? InteractiveViewer(
                            child: Image.memory(
                              Uint8List.fromList(pendingBytes),
                              fit: BoxFit.contain,
                            ),
                          )
                        : resolved.isNotEmpty
                            ? InteractiveViewer(
                                child: Image.network(
                                  resolved,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(tx('نەتوانرا وێنە باربکرێت')),
                                  ),
                                ),
                              )
                            : Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(tx('هیچ وێنەیەک نییە')),
                              ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<_PendingDocFile?> _pickDriverDocFile() async {
    final picked = await MediaPickService.pickImageOrPdf();
    if (picked == null) return null;
    if (picked.bytes.isEmpty) {
      _showSnack('نەتوانرا فایل بخوێنرێتەوە. تکایە وێنە یان PDF هەڵبژێرە.', error: true);
      return null;
    }
    final name = picked.name.toLowerCase();
    final ok = name.endsWith('.pdf') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp') ||
        name.endsWith('.gif');
    if (!ok) {
      _showSnack('تەنها وێنە (JPG/PNG/WEBP) یان PDF ڕێگەپێدراوە', error: true);
      return null;
    }
    return _PendingDocFile(picked.name, picked.bytes);
  }

  Future<void> _showAddCourierDialog({CourierItem? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: IraqPhoneFormatter.format(existing?.phone ?? ''));
    final homePhoneCtrl = TextEditingController(text: IraqPhoneFormatter.format(existing?.homePhone ?? ''));
    final passwordCtrl = TextEditingController();
    final infoCardCtrl = TextEditingController(text: existing?.infoCardNumber ?? '');
    final cityCtrl = TextEditingController(text: existing?.city ?? 'هەولێر');
    final motorTypeCtrl = TextEditingController(text: existing?.motorType ?? '');
    final plateCtrl = TextEditingController(text: existing?.plateNumber ?? 'KLR-402');
    final colorCtrl = TextEditingController(text: existing?.motorColor ?? 'ڕەش و سەوز');
    final yearCtrl = TextEditingController(text: existing?.modelYear ?? '2024');
    final cashCtrl = TextEditingController(text: (existing?.cashCollected ?? 0).toString());
    String bloodType = (existing?.bloodType.isNotEmpty == true) ? existing!.bloodType : 'O+';
    String status = existing?.status ?? 'active';
    bool isVerified = existing?.isVerified ?? true;
    bool isVehicleVerified = existing?.isVehicleVerified ?? true;
    bool isAccountActive = existing?.isAccountActive ?? true;
    String language = existing?.language ?? 'ku';
    bool obscurePassword = true;

    var existingDocs = List<DriverDocItem>.from(existing?.documents ?? const <DriverDocItem>[]);
    if (isEdit) {
      try {
        final raw = await widget.api.getDriverDocuments(existing.id);
        existingDocs = raw.map((d) {
          final dm = d as Map<String, dynamic>;
          return DriverDocItem(
            id: dm['id'] as int?,
            docType: dm['doc_type']?.toString() ?? '',
            documentNumber: dm['document_number']?.toString() ?? '',
            fileUrl: dm['file_url']?.toString(),
            status: dm['status']?.toString() ?? 'pending',
          );
        }).toList();
      } catch (_) {
        // Keep courier.documents fallback when the documents endpoint is unreachable.
      }
    }

    final infoCard = _findDoc(existingDocs, 'info_card');
    final national = _findDoc(existingDocs, 'national_id');
    final license = _findDoc(existingDocs, 'driver_license');
    final registration = _findDoc(existingDocs, 'vehicle_registration');

    if (infoCardCtrl.text.isEmpty && infoCard.documentNumber.isNotEmpty) {
      infoCardCtrl.text = infoCard.documentNumber;
    }

    final nationalNoCtrl = TextEditingController(text: national.documentNumber);
    final licenseNoCtrl = TextEditingController(text: license.documentNumber);
    final registrationNoCtrl = TextEditingController(text: registration.documentNumber);

    String infoCardStatus = infoCard.status;
    String nationalStatus = national.status;
    String licenseStatus = license.status;
    String registrationStatus = registration.status;
    String? infoCardUrl = infoCard.fileUrl;
    String? nationalUrl = national.fileUrl;
    String? licenseUrl = license.fileUrl;
    String? registrationUrl = registration.fileUrl;
    final originalInfoCardUrl = infoCard.fileUrl;
    final originalNationalUrl = national.fileUrl;
    final originalLicenseUrl = license.fileUrl;
    final originalRegistrationUrl = registration.fileUrl;
    int? infoCardDocId = infoCard.id;
    int? nationalDocId = national.id;
    int? licenseDocId = license.id;
    int? registrationDocId = registration.id;

    _PendingDocFile? infoCardFile;
    _PendingDocFile? nationalFile;
    _PendingDocFile? licenseFile;
    _PendingDocFile? registrationFile;
    bool saving = false;

    const dayLabels = <String>[
      'یەکشەممە',
      'دووشەممە',
      'سێشەممە',
      'چوارشەممە',
      'پێنجشەممە',
      'هەینی',
      'شەممە',
    ];
    List<Map<String, dynamic>> scheduleDays = [
      for (var d = 0; d <= 6; d++)
        {
          'weekday': d,
          'label_ku': dayLabels[d],
          'start_time': '09:00',
          'end_time': '22:00',
          'is_off': false,
        },
    ];
    bool scheduleEnabled = false;
    bool withinWorkingHours = true;

    if (isEdit) {
      try {
        final sched = await widget.api.getDriverSchedule(existing.id);
        final rawDays = sched['schedule'];
        scheduleEnabled = sched['has_schedule'] == true;
        withinWorkingHours = sched['within_working_hours'] != false;
        if (rawDays is List && rawDays.isNotEmpty) {
          scheduleDays = [
            for (final row in rawDays)
              if (row is Map)
                {
                  'weekday': (row['weekday'] as num?)?.toInt() ?? 0,
                  'label_ku': row['label_ku']?.toString() ??
                      dayLabels[((row['weekday'] as num?)?.toInt() ?? 0).clamp(0, 6)],
                  'start_time': (row['start_time']?.toString() ?? '09:00').substring(0, 5),
                  'end_time': (row['end_time']?.toString() ?? '22:00').substring(0, 5),
                  'is_off': row['is_off'] == true,
                },
          ];
          if (scheduleDays.length < 7) {
            final byDay = {for (final d in scheduleDays) d['weekday'] as int: d};
            scheduleDays = [
              for (var d = 0; d <= 6; d++)
                byDay[d] ??
                    {
                      'weekday': d,
                      'label_ku': dayLabels[d],
                      'start_time': '09:00',
                      'end_time': '22:00',
                      'is_off': false,
                    },
            ];
          }
        }
      } catch (_) {}
    }

    Future<void> pickDayTime({
      required int index,
      required String field,
      required void Function(void Function()) setDialogState,
    }) async {
      final raw = scheduleDays[index][field]?.toString() ?? '09:00';
      final parts = raw.split(':');
      final initial = TimeOfDay(
        hour: int.tryParse(parts.elementAtOrNull(0) ?? '') ?? 9,
        minute: int.tryParse(parts.elementAtOrNull(1) ?? '') ?? 0,
      );
      final pickerCtx = mounted ? this.context : null;
      if (pickerCtx == null) return;
      final picked = await showTimePicker(
        context: pickerCtx,
        initialTime: initial,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
          child: child ?? const SizedBox.shrink(),
        ),
      );
      if (picked == null) return;
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setDialogState(() => scheduleDays[index][field] = formatted);
    }

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dialogW = AdminBreakpoints.dialogWidth(ctx, max: 560);

          return AlertDialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
          actionsOverflowButtonSpacing: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFF113E2E)).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.two_wheeler_rounded, color: RC.fg(Color(0xFF113E2E)), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tx(isEdit ? 'دەستکاریکردنی هەموو بەشەکانی شۆفێر / گەیاندن' : 'زیادکردنی ماتۆرسواری نوێ'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: dialogW,
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 580),
            ),
            child: SizedBox(
            width: dialogW,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tx('١. زانیاری کەسی شۆفێر'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 10),
                  ResponsiveFormRow(
                    breakpoint: 460,
                    first: TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ناوی تەواوی شۆفێر *'),
                        prefixIcon: const Icon(Icons.person_outline, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    second: TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      inputFormatters: <TextInputFormatter>[IraqPhoneFormatter()],
                      decoration: InputDecoration(
                        labelText: tx('ژمارەی مۆبایل *'),
                        hintText: txn(IraqPhoneFormatter.hint),
                        prefixIcon: const Icon(Icons.phone_android_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ResponsiveFormRow(
                    breakpoint: 460,
                    first: TextField(
                      controller: homePhoneCtrl,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      inputFormatters: <TextInputFormatter>[IraqPhoneFormatter()],
                      decoration: InputDecoration(
                        labelText: tx('ژمارەی ماڵەوە'),
                        hintText: txn(IraqPhoneFormatter.hint),
                        prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    second: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: const ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'].contains(bloodType)
                          ? bloodType
                          : 'O+',
                      decoration: InputDecoration(
                        labelText: tx('جۆری خوێن'),
                        prefixIcon: const Icon(Icons.bloodtype_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: [
                        DropdownMenuItem(value: 'A+', child: Text(tx('A+'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'A-', child: Text(tx('A-'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'B+', child: Text(tx('B+'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'B-', child: Text(tx('B-'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'AB+', child: Text(tx('AB+'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'AB-', child: Text(tx('AB-'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'O+', child: Text(tx('O+'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'O-', child: Text(tx('O-'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setDialogState(() => bloodType = v ?? 'O+'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordCtrl,
                    obscureText: obscurePassword,
                    decoration: InputDecoration(
                      labelText: tx(isEdit
                          ? AppStrings.tr('password_new_optional', widget.lang)
                          : '${AppStrings.tr('password_label', widget.lang)} *'),
                      hintText: txn(isEdit ? 'بەجێی بهێڵە ئەگەر نەگۆڕیت' : 'کەمترین ٦ پیت'),
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                      suffixIcon: IconButton(
                        onPressed: () => setDialogState(() => obscurePassword = !obscurePassword),
                        icon: Icon(
                          obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 20,
                        ),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ResponsiveFormRow(
                    breakpoint: 460,
                    first: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: cityCtrl.text,
                      decoration: InputDecoration(
                        labelText: tx('شار / دەڤەر'),
                        prefixIcon: const Icon(Icons.location_city_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: [
                        DropdownMenuItem(value: 'هەولێر', child: Text(tx('هەولێر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'سلێمانی', child: Text(tx('سلێمانی'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'دهۆک', child: Text(tx('دهۆک'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'کەلار', child: Text(tx('کەلار'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setDialogState(() => cityCtrl.text = v ?? 'هەولێر'),
                    ),
                    second: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: status,
                      decoration: InputDecoration(
                        labelText: tx('دۆخی کارکردنی دلیڤەری'),
                        prefixIcon: const Icon(Icons.toggle_on_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: [
                        DropdownMenuItem(value: 'active', child: Text(tx('🟢 چالاک (بەردەست)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'on_the_way', child: Text(tx('🟡 لە دلیڤەری (سەرقاڵ)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'offline', child: Text(tx('⚪ ناچالاک (ئۆفلاین)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setDialogState(() => status = v ?? 'active'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(tx('٢. زانیاری ماتۆڕ (جۆر / تابلۆ / ڕەنگ)'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 10),
                  ResponsiveFormRow(
                    breakpoint: 460,
                    first: TextField(
                      controller: motorTypeCtrl,
                      decoration: InputDecoration(
                        labelText: tx('جۆری ماتۆڕ *'),
                        prefixIcon: const Icon(Icons.two_wheeler_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    second: TextField(
                      controller: plateCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ژمارەی تابلۆی ماتۆڕ *'),
                        prefixIcon: const Icon(Icons.pin_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ResponsiveFormRow(
                    breakpoint: 460,
                    first: TextField(
                      controller: colorCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ڕەنگی ماتۆڕ'),
                        prefixIcon: const Icon(Icons.palette_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    second: TextField(
                      controller: yearCtrl,
                      decoration: InputDecoration(
                        labelText: tx('مۆدێل / ساڵ'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(tx('٣. دارایی و پشتڕاستکردنەوە (KYC & Finance)'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cashCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tx('کاشی کۆکراوە (COD د.ع)'),
                      prefixIcon: const Icon(Icons.payments_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(tx('٤. بەڵگەنامە یاساییەکان (وێنە یان PDF)'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 6),
                  Text(
                    tx('بۆ هەر بەڵگەیەک دەتوانیت وێنە (.jpg/.png) یان فایل PDF بار بکەیت'),
                    style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF64748B))),
                  ),
                  const SizedBox(height: 10),
                  _buildAdminDocUploadCard(
                    title: _docTypeLabel('info_card'),
                    numberCtrl: infoCardCtrl,
                    status: infoCardStatus,
                    existingUrl: infoCardUrl,
                    pendingName: infoCardFile?.name,
                    pendingBytes: infoCardFile?.bytes,
                    onStatus: (v) => setDialogState(() => infoCardStatus = v),
                    onPick: () async {
                      final f = await _pickDriverDocFile();
                      if (f != null) setDialogState(() => infoCardFile = f);
                    },
                    onClear: () => setDialogState(() {
                      infoCardFile = null;
                      infoCardUrl = null;
                    }),
                    onPreview: () => _previewDocumentFile(
                      title: _docTypeLabel('info_card'),
                      url: infoCardUrl,
                      pendingBytes: infoCardFile?.bytes,
                      pendingName: infoCardFile?.name,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildAdminDocUploadCard(
                    title: _docTypeLabel('national_id'),
                    numberCtrl: nationalNoCtrl,
                    status: nationalStatus,
                    existingUrl: nationalUrl,
                    pendingName: nationalFile?.name,
                    pendingBytes: nationalFile?.bytes,
                    onStatus: (v) => setDialogState(() => nationalStatus = v),
                    onPick: () async {
                      final f = await _pickDriverDocFile();
                      if (f != null) setDialogState(() => nationalFile = f);
                    },
                    onClear: () => setDialogState(() {
                      nationalFile = null;
                      nationalUrl = null;
                    }),
                    onPreview: () => _previewDocumentFile(
                      title: _docTypeLabel('national_id'),
                      url: nationalUrl,
                      pendingBytes: nationalFile?.bytes,
                      pendingName: nationalFile?.name,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildAdminDocUploadCard(
                    title: _docTypeLabel('driver_license'),
                    numberCtrl: licenseNoCtrl,
                    status: licenseStatus,
                    existingUrl: licenseUrl,
                    pendingName: licenseFile?.name,
                    pendingBytes: licenseFile?.bytes,
                    onStatus: (v) => setDialogState(() => licenseStatus = v),
                    onPick: () async {
                      final f = await _pickDriverDocFile();
                      if (f != null) setDialogState(() => licenseFile = f);
                    },
                    onClear: () => setDialogState(() {
                      licenseFile = null;
                      licenseUrl = null;
                    }),
                    onPreview: () => _previewDocumentFile(
                      title: _docTypeLabel('driver_license'),
                      url: licenseUrl,
                      pendingBytes: licenseFile?.bytes,
                      pendingName: licenseFile?.name,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildAdminDocUploadCard(
                    title: _docTypeLabel('vehicle_registration'),
                    numberCtrl: registrationNoCtrl,
                    status: registrationStatus,
                    existingUrl: registrationUrl,
                    pendingName: registrationFile?.name,
                    pendingBytes: registrationFile?.bytes,
                    onStatus: (v) => setDialogState(() => registrationStatus = v),
                    onPick: () async {
                      final f = await _pickDriverDocFile();
                      if (f != null) setDialogState(() => registrationFile = f);
                    },
                    onClear: () => setDialogState(() {
                      registrationFile = null;
                      registrationUrl = null;
                    }),
                    onPreview: () => _previewDocumentFile(
                      title: _docTypeLabel('vehicle_registration'),
                      url: registrationUrl,
                      pendingBytes: registrationFile?.bytes,
                      pendingName: registrationFile?.name,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(tx('٥. کاتی کارکردن'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 6),
                  Text(
                    tx('بۆ هەر ڕۆژێک کاتی دەستپێکردن و کۆتایی دیاری بکە. بەتاڵ = بێ سنوور.'),
                    style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF64748B))),
                  ),
                  if (isEdit && scheduleEnabled) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: RC.bg(withinWorkingHours ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tx(withinWorkingHours
                            ? 'ئێستا لەناو کاتی کارکردندایە'
                            : 'ئێستا دەرەوەی کاتی کارکردنە'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: RC.fg(withinWorkingHours ? const Color(0xFF166534) : const Color(0xFFB91C1C)),
                        ),
                      ),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      tx('دیاریکردنی کاتی کارکردنی هەفتانە'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    value: scheduleEnabled,
                    activeThumbColor: RC.bg(Color(0xFF113E2E)),
                    onChanged: (v) => setDialogState(() => scheduleEnabled = v),
                  ),
                  if (scheduleEnabled) ...[
                    const SizedBox(height: 4),
                    for (var i = 0; i < scheduleDays.length; i++) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          border: Border.all(color: RC.bg(const Color(0xFFE2E8F0))),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tx(scheduleDays[i]['label_ku']?.toString() ?? dayLabels[i]),
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                  ),
                                ),
                                Text(tx('پشوو'), style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF64748B)))),
                                Switch(
                                  value: scheduleDays[i]['is_off'] == true,
                                  activeThumbColor: RC.bg(Color(0xFFDC2626)),
                                  onChanged: (v) => setDialogState(() => scheduleDays[i]['is_off'] = v),
                                ),
                              ],
                            ),
                            if (scheduleDays[i]['is_off'] != true)
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => pickDayTime(
                                        index: i,
                                        field: 'start_time',
                                        setDialogState: setDialogState,
                                      ),
                                      child: Text(
                                        tx('دەستپێکردن: ${scheduleDays[i]['start_time']}'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => pickDayTime(
                                        index: i,
                                        field: 'end_time',
                                        setDialogState: setDialogState,
                                      ),
                                      child: Text(
                                        tx('کۆتایی: ${scheduleDays[i]['end_time']}'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 14),
                  Text(tx('٦. زمانەکان'), style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF113E2E)))),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AdminSurfaces.of(context).chipFill,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final opt in [
                          ('ku', AppStrings.tr('lang_ku', widget.lang)),
                          ('ar', AppStrings.tr('lang_ar', widget.lang)),
                          ('en', AppStrings.tr('lang_en', widget.lang)),
                        ])
                          ChoiceChip(
                            showCheckmark: false,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            label: Text(
                              tx(opt.$2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                            selected: language == opt.$1,
                            selectedColor: RC.bg(Colors.white),
                            backgroundColor: Colors.transparent,
                            side: BorderSide(
                              color: language == opt.$1 ? RC.bg(Color(0xFF16A34A)) : Colors.transparent,
                            ),
                            onSelected: (_) => setDialogState(() => language = opt.$1),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tx('بلۆک کردنی هەژمار (Block account)'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(
                      tx(isAccountActive
                          ? 'هەژمار چالاکە — دەتوانێت بچێتە ژوورەوە'
                          : 'بلۆکە — دەبێت پەیوەندی بە ئادمین بکات (WhatsApp/Telegram)'),
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: !isAccountActive,
                    activeTrackColor: RC.bg(Color(0xFFFECACA)),
                    activeThumbColor: RC.bg(Color(0xFFDC2626)),
                    onChanged: (v) => setDialogState(() => isAccountActive = !v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tx('پشتڕاستکردنەوەی شۆفێر (KYC Driver Verified)'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(tx('ڕێگەپێدراوە بۆ وەرگرتنی داواکاری لە ئەپی گەیاندن'), style: TextStyle(fontSize: 11)),
                    value: isVerified,
                    activeThumbColor: RC.bg(Color(0xFF113E2E)),
                    onChanged: (v) => setDialogState(() => isVerified = v),
                  ),
                  SwitchListTile(
                    title: Text(tx('پشتڕاستکردنەوەی ماتۆڕ (Vehicle Verified)'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    value: isVehicleVerified,
                    activeThumbColor: RC.bg(Color(0xFF113E2E)),
                    onChanged: (v) => setDialogState(() => isVehicleVerified = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: Text(tx('پاشگەزبوونەوە'), style: TextStyle(color: RC.fg(Colors.grey))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: RC.bg(Color(0xFF113E2E)),
                foregroundColor: RC.fg(Colors.white),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final phone = phoneCtrl.text.trim();
                      final password = passwordCtrl.text.trim();
                      if (name.isEmpty || phone.isEmpty) {
                        _showSnack('تکایە ناو و ژمارەی مۆبایل بنووسە', error: true);
                        return;
                      }
                      if (!isEdit && password.length < 6) {
                        _showSnack('تکایە وشەی نهێنی بنووسە (کەمترین ٦ پیت)', error: true);
                        return;
                      }
                      if (isEdit && password.isNotEmpty && password.length < 6) {
                        _showSnack('وشەی نهێنی دەبێت لانیکەم ٦ پیت بێت', error: true);
                        return;
                      }
                      setDialogState(() => saving = true);

                      try {
                        // Upload any newly picked files first (image / PDF)
                        Future<String?> uploadMaybe(_PendingDocFile? file, String? currentUrl) async {
                          if (file == null) return currentUrl;
                          final up = await widget.api.uploadMedia(file.bytes, file.name);
                          return up['url']?.toString() ?? currentUrl;
                        }

                        infoCardUrl = await uploadMaybe(infoCardFile, infoCardUrl);
                        nationalUrl = await uploadMaybe(nationalFile, nationalUrl);
                        licenseUrl = await uploadMaybe(licenseFile, licenseUrl);
                        registrationUrl = await uploadMaybe(registrationFile, registrationUrl);

                        final payload = <String, dynamic>{
                          'name': name,
                          'phone': phone,
                          'city': cityCtrl.text,
                          'motor_type': motorTypeCtrl.text.trim(),
                          'plate_number': plateCtrl.text.trim(),
                          'motor_color': colorCtrl.text.trim(),
                          'model_year': yearCtrl.text.trim(),
                          'blood_type': bloodType,
                          'home_phone': homePhoneCtrl.text.trim(),
                          'info_card_number': infoCardCtrl.text.trim(),
                          'is_verified': isVerified,
                          'is_vehicle_verified': isVehicleVerified,
                          'is_online': status == 'active' || status == 'on_the_way',
                          'is_active': isAccountActive,
                          'language': language,
                          'cash_collected_hand': num.tryParse(cashCtrl.text.trim()) ?? 0,
                          'national_id_number': nationalNoCtrl.text.trim(),
                          'license_number': licenseNoCtrl.text.trim(),
                          'registration_number': registrationNoCtrl.text.trim(),
                          'info_card_file_url': infoCardUrl ?? '',
                          'national_id_file_url': nationalUrl ?? '',
                          'license_file_url': licenseUrl ?? '',
                          'registration_file_url': registrationUrl ?? '',
                          'info_card_status': infoCardStatus,
                          'national_id_status': nationalStatus,
                          'license_status': licenseStatus,
                          'registration_status': registrationStatus,
                          if (password.isNotEmpty) 'password': password,
                        };

                        Future<void> saveScheduleFor(int driverProfileId) async {
                          final days = scheduleEnabled
                              ? [
                                  for (final d in scheduleDays)
                                    {
                                      'weekday': d['weekday'],
                                      'start_time': d['start_time'],
                                      'end_time': d['end_time'],
                                      'is_off': d['is_off'] == true,
                                    },
                                ]
                              : <Map<String, dynamic>>[];
                          await widget.api.updateDriverSchedule(driverProfileId, days);
                        }

                        if (isEdit) {
                          await widget.api.updateDriver(existing.id, payload);

                          Future<void> syncDoc({
                            required int? id,
                            required _PendingDocFile? file,
                            required String number,
                            required String st,
                            required String? url,
                            required String? originalUrl,
                          }) async {
                            if (id == null) return;
                            final cleared = (originalUrl != null && originalUrl.isNotEmpty) &&
                                (url == null || url.isEmpty) &&
                                file == null;
                            if (file != null) {
                              await widget.api.uploadDriverDocumentFile(
                                id,
                                file.bytes,
                                file.name,
                                documentNumber: number,
                                status: st,
                              );
                            } else {
                              await widget.api.updateDriverDocument(
                                id,
                                documentNumber: number,
                                status: st,
                                clearFile: cleared,
                              );
                            }
                          }

                          await syncDoc(
                            id: infoCardDocId,
                            file: infoCardFile,
                            number: infoCardCtrl.text.trim(),
                            st: infoCardStatus,
                            url: infoCardUrl,
                            originalUrl: originalInfoCardUrl,
                          );
                          await syncDoc(
                            id: nationalDocId,
                            file: nationalFile,
                            number: nationalNoCtrl.text.trim(),
                            st: nationalStatus,
                            url: nationalUrl,
                            originalUrl: originalNationalUrl,
                          );
                          await syncDoc(
                            id: licenseDocId,
                            file: licenseFile,
                            number: licenseNoCtrl.text.trim(),
                            st: licenseStatus,
                            url: licenseUrl,
                            originalUrl: originalLicenseUrl,
                          );
                          await syncDoc(
                            id: registrationDocId,
                            file: registrationFile,
                            number: registrationNoCtrl.text.trim(),
                            st: registrationStatus,
                            url: registrationUrl,
                            originalUrl: originalRegistrationUrl,
                          );
                          await saveScheduleFor(existing.id);
                        } else {
                          final created = await widget.api.createDriver(payload);
                          final createdData = created['data'];
                          final createdId = createdData is Map
                              ? (createdData['id'] as num?)?.toInt()
                              : null;
                          if (createdId != null) {
                            try {
                              await saveScheduleFor(createdId);
                            } catch (_) {}
                          }
                          final tempPass = created['temporary_password']?.toString();
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadFromBackend();
                          _showSnack('شۆفێری نوێ بە بەڵگەنامەکان زیادکرا ✅');
                          if (tempPass != null &&
                              tempPass.isNotEmpty &&
                              mounted) {
                            await showTemporaryPasswordDialog(
                              context,
                              title: 'وشەی نهێنی کاتی شۆفێر',
                              password: tempPass,
                              accountLabel: phoneCtrl.text.trim(),
                            );
                          }
                          return;
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadFromBackend();
                        _showSnack(isEdit
                            ? 'هەموو بەشەکانی شۆفێر و بەڵگەنامەکان نوێکرانەوە ✅'
                            : 'شۆفێری نوێ بە بەڵگەنامەکان زیادکرا ✅');
                      } catch (e) {
                        setDialogState(() => saving = false);
                        _showSnack(e.toString(), error: true);
                      }
                    },
              child: saving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      tx(isEdit ? 'پاشەکەوتکردنی هەموو گۆڕانکارییەکان' : 'زیادکردنی شۆفێر'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ],
        );
        },
      ),
    );
  }

  Widget _buildAdminDocUploadCard({
    required String title,
    required TextEditingController numberCtrl,
    required String status,
    required String? existingUrl,
    required String? pendingName,
    List<int>? pendingBytes,
    required ValueChanged<String> onStatus,
    required VoidCallback onPick,
    required VoidCallback onClear,
    required VoidCallback onPreview,
  }) {
    final hasFile = (pendingName != null && pendingName.isNotEmpty) ||
        (existingUrl != null && existingUrl.isNotEmpty);
    final fileLabel = _fileDisplayName(pendingName, existingUrl);
    final isPdf = _isPdfNameOrUrl(pendingName) ||
        (pendingBytes == null && _isPdfNameOrUrl(existingUrl));
    final hasPendingImage = pendingBytes != null &&
        pendingBytes.isNotEmpty &&
        !_isPdfNameOrUrl(pendingName);
    final resolvedUrl = widget.api.resolveMediaUrl(existingUrl);
    final canShowNetworkThumb = !hasPendingImage &&
        resolvedUrl.isNotEmpty &&
        _isImageNameOrUrl(existingUrl);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RC.bg(Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RC.bg(Color(0xFFE2E8F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.badge_outlined, size: 18, color: RC.fg(Color(0xFF113E2E))),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tx(title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status == 'verified'
                      ? RC.bg(Color(0xFFDCFCE7))
                      : status == 'rejected'
                          ? RC.bg(Color(0xFFFEE2E2))
                          : RC.bg(Color(0xFFFEF3C7)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tx(status == 'verified'
                      ? 'پشتڕاستکراوە'
                      : status == 'rejected'
                          ? 'ڕەتکراوە'
                          : 'چاوەڕوان'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: status == 'verified'
                        ? RC.bg(Color(0xFF16A34A))
                        : status == 'rejected'
                            ? RC.bg(Color(0xFFDC2626))
                            : RC.bg(Color(0xFFD97706)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: numberCtrl,
            decoration: InputDecoration(
              labelText: tx('ژمارەی بەڵگەنامە'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: status,
            decoration: InputDecoration(
              labelText: tx('دۆخی پشتڕاستکردنەوە'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              isDense: true,
            ),
            items: [
              DropdownMenuItem(value: 'pending', child: Text(tx('چاوەڕوانی پشکنین'), maxLines: 1, overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'verified', child: Text(tx('پشتڕاستکراوە'), maxLines: 1, overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'rejected', child: Text(tx('ڕەتکراوە'), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v != null) onStatus(v);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onPressed: onPick,
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text(
                    tx(hasFile ? 'گۆڕینی وێنە / PDF' : 'بارکردنی وێنە / PDF'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (hasFile) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: tx('سڕینەوەی فایل'),
                  onPressed: onClear,
                  icon: Icon(Icons.delete_outline, color: RC.fg(Color(0xFFDC2626))),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (hasFile)
            InkWell(
              onTap: onPreview,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AdminSurfaces.of(context).card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: RC.bg(Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: hasPendingImage
                            ? Image.memory(
                                Uint8List.fromList(pendingBytes),
                                fit: BoxFit.cover,
                              )
                            : canShowNetworkThumb
                                ? Image.network(
                                    resolvedUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                      color: AdminSurfaces.of(context).chipFill,
                                      child: Icon(
                                        isPdf ? Icons.picture_as_pdf_rounded : Icons.broken_image_outlined,
                                        color: isPdf ? RC.fg(Color(0xFFDC2626)) : RC.bg(Color(0xFF64748B)),
                                      ),
                                    ),
                                  )
                                : ColoredBox(
                                    color: AdminSurfaces.of(context).chipFill,
                                    child: Icon(
                                      isPdf ? Icons.picture_as_pdf_rounded : Icons.image_outlined,
                                      color: isPdf ? RC.fg(Color(0xFFDC2626)) : RC.bg(Color(0xFF64748B)),
                                    ),
                                  ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx(fileLabel),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tx(isPdf ? 'PDF — کرتە بکە بۆ کردنەوە' : 'وێنە — کرتە بکە بۆ بینین'),
                            style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF64748B))),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isPdf ? Icons.open_in_new_rounded : Icons.visibility_rounded,
                      color: RC.fg(Color(0xFF113E2E)),
                    ),
                  ],
                ),
              ),
            )
          else
            Row(
              children: [
                Icon(Icons.insert_drive_file_outlined, size: 16, color: RC.fg(Color(0xFF64748B))),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tx('هیچ فایلێک هەڵنەبژێردراوە'),
                    style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF64748B))),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _showCourierDetailsDialog(CourierItem courier) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundImage: NetworkImage(courier.avatarUrl),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx(courier.name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      tx(courier.phone),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: RC.fg(Color(0xFF64748B))),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _buildStatusBadge(courier.status),
          ],
        ),
        content: SizedBox(
          width: AdminBreakpoints.dialogWidth(ctx, max: 460),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 540),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildDetailRow('شار / دەڤەر', courier.city),
                  const Divider(height: 16),
                  _buildDetailRow('ژمارەی ماڵەوە', courier.homePhone.isEmpty ? '—' : courier.homePhone, ltrValue: courier.homePhone.isNotEmpty),
                  const Divider(height: 16),
                  _buildDetailRow('جۆری خوێن', courier.bloodType.isEmpty ? '—' : courier.bloodType, ltrValue: true),
                  const Divider(height: 16),
                  _buildDetailRow('کارتی زانیاری', courier.infoCardNumber.isEmpty ? '—' : courier.infoCardNumber, ltrValue: courier.infoCardNumber.isNotEmpty),
                  const Divider(height: 16),
                  _buildDetailRow(
                    'کارتی نیشتیمانی',
                    _findDoc(courier.documents, 'national_id').documentNumber.isEmpty
                        ? '—'
                        : _findDoc(courier.documents, 'national_id').documentNumber,
                    ltrValue: _findDoc(courier.documents, 'national_id').documentNumber.isNotEmpty,
                  ),
                  const Divider(height: 16),
                  _buildDetailRow('داواکارییەکانی ئەمڕۆ', '${courier.todayOrders} داواکاری'),
                  const Divider(height: 16),
                  _buildDetailRow('جۆری ماتۆڕ', courier.motorType),
                  const Divider(height: 16),
                  _buildDetailRow('ژمارەی تابلۆی ماتۆڕ', courier.plateNumber, ltrValue: true),
                  const Divider(height: 16),
                  _buildDetailRow('ڕەنگی ماتۆڕ', '${courier.motorColor} • ${courier.modelYear}'),
                  const Divider(height: 16),
                  _buildDetailRow('پارەی کاش لەدەست (COD)', '${courier.cashCollected} د.ع'),
                  const Divider(height: 16),
                  _buildDetailRow('باڵانسی واڵێت', '${courier.walletBalance} د.ع'),
                  const Divider(height: 16),
                  _buildDetailRow(
                    AppStrings.tr('status', widget.lang),
                    courier.isVerified
                        ? AppStrings.statusLabel('approved', widget.lang)
                        : AppStrings.statusLabel('pending', widget.lang),
                  ),
                  const Divider(height: 16),
                  _buildDetailRow(
                    AppStrings.tr('language', widget.lang),
                    AppStrings.tr(
                      courier.language == 'ar'
                          ? 'lang_ar'
                          : courier.language == 'en'
                              ? 'lang_en'
                              : 'lang_ku',
                      widget.lang,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(tx('بەڵگەنامە یاساییەکان'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                  const SizedBox(height: 8),
                  ...(['info_card', 'national_id', 'driver_license', 'vehicle_registration'].map((type) {
                    final doc = _findDoc(courier.documents, type);
                    final statusKu = doc.status == 'verified'
                        ? 'پشتڕاستکراوە'
                        : doc.status == 'rejected'
                            ? 'ڕەتکراوە'
                            : 'چاوەڕوان';
                    final hasFile = doc.fileUrl != null && doc.fileUrl!.isNotEmpty;
                    final fileHint = !hasFile
                        ? 'بێ فایل'
                        : (_isPdfNameOrUrl(doc.fileUrl) ? 'PDF' : 'وێنە');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tx(_docTypeLabel(type)),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              tx('$statusKu • $fileHint'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: doc.status == 'verified'
                                    ? RC.bg(Color(0xFF16A34A))
                                    : doc.status == 'rejected'
                                        ? RC.bg(Color(0xFFDC2626))
                                        : RC.bg(Color(0xFFD97706)),
                              ),
                            ),
                          ),
                          if (hasFile) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: tx('بینین / کردنەوە'),
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                              onPressed: () => _previewDocumentFile(
                                title: _docTypeLabel(type),
                                url: doc.fileUrl,
                              ),
                              icon: Icon(
                                _isPdfNameOrUrl(doc.fileUrl)
                                    ? Icons.picture_as_pdf_rounded
                                    : Icons.visibility_rounded,
                                size: 18,
                                color: RC.fg(Color(0xFF113E2E)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  })),
                ],
              ),
            ),
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _showAddCourierDialog(existing: courier);
            },
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: Text(tx('دەستکاریکردنی هەموو بەشەکان')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(const Color(0xFFDC2626)),
              foregroundColor: RC.fg(Colors.white),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: Text(tx('داخستن'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool ltrValue = false}) {
    return ResponsiveDetailRow(
      label: label,
      value: value,
      ltrValue: ltrValue,
      labelStyle: TextStyle(color: AdminSurfaces.of(context).textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
      valueStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: RC.fg(Color(0xFF0F172A))),
    );
  }

  // ============================================================================
  // BUILD SCREEN
  // ============================================================================
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
      child: Container(
        color: AdminSurfaces.of(context).canvas,
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: AdminBreakpoints.pagePadH(context), vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Top Header Area (Title, Subtitle, Search, Bell, Profile)
              _buildTopHeader(),
              const SizedBox(height: 16),

              // 2. Bulk delete + add courier
              BulkDeleteBar(
                lang: widget.lang,
                selectionMode: _selectionMode,
                selectedCount: _selectedIds.length,
                totalCount: _filteredCouriers.length,
                busy: _bulkBusy,
                onToggleSelectionMode: _toggleSelectionMode,
                onSelectAll: _selectAllFilteredCouriers,
                onClearSelection: _clearSelection,
                onDeleteSelected: () => _bulkDeleteCouriers(deleteAll: false),
                onDeleteAll: () => _bulkDeleteCouriers(deleteAll: true),
                extraActions: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: RC.bg(Color(0xFF113E2E)),
                      foregroundColor: RC.fg(Colors.white),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: _bulkBusy ? null : () => _showAddCourierDialog(),
                    icon: Icon(Icons.add, size: 18, color: RC.fg(Colors.white)),
                    label: Text(
                      AppStrings.tr('add_courier', widget.lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3. Row of 4 KPI Metric Cards (Right to Left)
              _buildKpiSummaryRow(),
              const SizedBox(height: 20),

              // 4. Main Two-Column Content: Left Column Table, Right Column Map
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 1120;
                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Left visually in RTL (Flex 62): Filter Bar & Couriers Table
                        Expanded(
                          flex: 62,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildFilterBar(),
                              const SizedBox(height: 14),
                              _buildCouriersTableCard(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        // Right visually in RTL (Flex 38): Couriers Map Card
                        Expanded(
                          flex: 38,
                          child: _buildCouriersMapCard(),
                        ),
                      ],
                    );
                  } else {
                    return Column(
                      children: [
                        _buildCouriersMapCard(),
                        const SizedBox(height: 20),
                        _buildFilterBar(),
                        const SizedBox(height: 14),
                        _buildCouriersTableCard(),
                      ],
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String text;

  const _LegendItem({required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          tx(text),
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF64748B))),
        ),
      ],
    );
  }
}
