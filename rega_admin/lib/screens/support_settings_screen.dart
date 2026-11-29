import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../core/services/excel_backup_service.dart';
import '../widgets/admin_top_header.dart';
import 'catalog_zones_screen.dart';
import 'marketing_screen.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';

part 'support/support_state_access.dart';
part 'support/support_ui_header.dart';
part 'support/support_ui_tabs.dart';
part 'support/support_ui_cards.dart';

class SupportSettingsScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;
  final VoidCallback? onChanged;

  const SupportSettingsScreen({
    super.key,
    required this.api,
    required this.lang,
    this.onChanged,
  });

  @override
  State<SupportSettingsScreen> createState() => _SupportSettingsScreenState();
}

class _SupportSettingsScreenState extends State<SupportSettingsScreen> with _SupportSettingsScreenStateAccess, _SupportSettingsScreenUiHeader, _SupportSettingsScreenUiTabs, _SupportSettingsScreenUiCards {
  // 0 گشتی, 1 هەژمار, 2 ئاگادارکردنەوە, 3 پارەدان, 4 ئاسایش,
  // 5 بەشەکانی ئەپ, 6 ئاگاداری کڕیار, 7 کۆپۆن و ڕیکلام
  int _selectedSubTab = 0;

  List<Map<String, dynamic>> _adminStaff = [];
  bool _loadingStaff = false;
  bool _exportingExcel = false;
  bool _loadingBackups = false;
  String? _downloadingBackupFile;
  List<Map<String, dynamic>> _storedBackups = [];

  // Text Controllers
  final _searchCtrl = TextEditingController();
  final _platformNameCtrl = TextEditingController(text: 'REGA');
  final _phoneCtrl = TextEditingController(text: '0750 000 0000');
  final _whatsappCtrl = TextEditingController(text: '+9647700001122');
  final _telegramCtrl = TextEditingController(text: '+9647700001122');
  final _telegramUserCtrl = TextEditingController(text: 'rega_support');
  final _emailCtrl = TextEditingController(text: 'info@rega.krd');
  final _hoursCtrl = TextEditingController(text: '23:00 - 9:00');
  final _deliveryFeeCtrl = TextEditingController(text: '2500');
  final _commissionCtrl = TextEditingController(text: '10');

  // Additional Payment & Finance Controllers
  final _driverShareCtrl = TextEditingController(text: '80');
  final _minOrderCtrl = TextEditingController(text: '5000');
  final _maxCodCtrl = TextEditingController(text: '150000');
  final _driverMinPayoutCtrl = TextEditingController(text: '10000');
  final _vendorMinPayoutCtrl = TextEditingController(text: '25000');

  // Payment Gateways States
  final bool _enableCod = true;
  String _payoutSchedule = 'هەفتانە';
  String _primaryCurrency = 'دیناری عێراقی';

  // Security States
  bool _twoFactorAuth = false;
  bool _autoLogoutIdle = true;
  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  // Notification States
  bool _notifyNewCustomer = true;
  bool _notifySystemAlert = true;
  bool _notifySms = false;
  bool _notifySound = true;

  // Dropdown States — legacy single-circle fallback; multi-city lives in شارەکانی کار.
  String _selectedCity = 'کەلار';
  String _selectedDistance = '١٠ کیلۆمەتر';
  String _selectedRole = 'بەڕێوەبەر';
  List<Map<String, dynamic>> _serviceCities = [];
  int? _legacyCityId;

  static int _distanceLabelToKm(String label) {
    if (label.contains('٢٠') || label.startsWith('20')) return 20;
    if (label.contains('١٥') || label.startsWith('15')) return 15;
    if (label.contains('٥') || label.startsWith('5')) return 5;
    return 10;
  }

  static String _kmToDistanceLabel(int km) {
    switch (km) {
      case 5:
        return '٥ کیلۆمەتر';
      case 15:
        return '١٥ کیلۆمەتر';
      case 20:
        return '٢٠ کیلۆمەتر';
      default:
        return '١٠ کیلۆمەتر';
    }
  }

  // Toggle Switches matching screenshot
  bool _acceptOrders = true;
  bool _notifyNewOrder = true;
  bool _notifyDeliveryStatus = true;
  bool _notifyNewVendor = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadAdminStaff();
    _loadStoredBackups();
  }

  Future<void> _loadStoredBackups() async {
    setState(() => _loadingBackups = true);
    try {
      final list = await ExcelBackupService(widget.api).listStoredBackups();
      if (!mounted) return;
      setState(() => _storedBackups = list);
    } catch (_) {
      if (!mounted) return;
      setState(() => _storedBackups = []);
    } finally {
      if (mounted) setState(() => _loadingBackups = false);
    }
  }

  Future<void> _loadSettings() async {
    try {
      final results = await Future.wait([
        widget.api.getSettings(),
        widget.api.getServiceCities(),
      ]);
      final data = results[0] as Map<String, dynamic>;
      final cities = (results[1] as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _serviceCities = cities;
        if (data.containsKey('default_delivery_fee')) {
          _deliveryFeeCtrl.text = data['default_delivery_fee'].toString();
        }
        if (data.containsKey('default_commission_rate')) {
          _commissionCtrl.text = data['default_commission_rate'].toString();
        }
        if (data.containsKey('working_hours')) {
          _hoursCtrl.text = data['working_hours'].toString();
        }
        if (data.containsKey('support_phone')) {
          _phoneCtrl.text = IraqPhoneFormatter.format(data['support_phone'].toString());
        }
        if (data.containsKey('whatsapp_number')) {
          _whatsappCtrl.text = IraqPhoneFormatter.format(data['whatsapp_number'].toString());
        }
        if (data.containsKey('telegram_number')) {
          _telegramCtrl.text = IraqPhoneFormatter.format(data['telegram_number'].toString());
        }
        if (data.containsKey('telegram_username')) {
          _telegramUserCtrl.text = data['telegram_username'].toString();
        }
        if (data.containsKey('platform_name')) {
          _platformNameCtrl.text = data['platform_name'].toString();
        }
        if (data.containsKey('service_radius_km')) {
          final km = int.tryParse(data['service_radius_km'].toString()) ?? 10;
          _selectedDistance = _kmToDistanceLabel(km);
        }
        if (data.containsKey('service_area_name')) {
          final city = data['service_area_name'].toString().trim();
          _selectedCity = city.isNotEmpty ? city : 'کەلار';
        }
        // Prefer matching an active service city for legacy single-circle fallback.
        Map<String, dynamic>? matched;
        for (final c in cities) {
          if (c['name_ku']?.toString() == _selectedCity) {
            matched = c;
            break;
          }
        }
        matched ??= cities.isNotEmpty ? cities.first : null;
        if (matched != null) {
          _legacyCityId = (matched['id'] as num?)?.toInt();
          _selectedCity = matched['name_ku']?.toString() ?? _selectedCity;
          final km = (matched['radius_km'] as num?)?.toInt();
          if (km != null) _selectedDistance = _kmToDistanceLabel(km);
        }
      });
    } catch (_) {}
  }

  Future<void> _loadAdminStaff() async {
    setState(() => _loadingStaff = true);
    try {
      final list = await widget.api.getAdminStaff();
      if (!mounted) return;
      setState(() {
        _adminStaff = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loadingStaff = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingStaff = false);
    }
  }

  void _showCreateAdminDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: existing?['email']?.toString() ?? '');
    final passwordCtrl = TextEditingController();
    bool isActive = existing?['is_active'] != false;
    bool saving = false;
    bool obscurePassword = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
          actionsOverflowButtonSpacing: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            tx(isEdit ? 'دەستکاریکردنی هەژماری ئەدمین' : 'دروستکردنی هەژماری ئەدمین'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 520),
            ),
            child: SizedBox(
              width: AdminBreakpoints.dialogWidth(ctx, max: 420),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ناو *'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      decoration: InputDecoration(
                        labelText: tx('مۆبایل *'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: tx('ئیمەیڵ *'),
                        hintText: tx('admin@example.com'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passwordCtrl,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: txn(isEdit ? 'وشەی نهێنی نوێ (ئارەزوومەندانە)' : 'وشەی نهێنی *'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        suffixIcon: IconButton(
                          onPressed: () => setDialogState(() => obscurePassword = !obscurePassword),
                          icon: Icon(obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: InputDecoration(
                        labelText: tx('ڕۆڵ'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        tx('ئەدمین'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                      title: Text(tx('چالاک'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: Text(tx('پاشگەزبوونەوە')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: RC.bg(Color(0xFFEA580C)),
                foregroundColor: RC.fg(Colors.white),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final phone = phoneCtrl.text.trim();
                      final email = emailCtrl.text.trim();
                      final pass = passwordCtrl.text.trim();
                      if (name.isEmpty || phone.isEmpty) {
                        _showSnack('ناو و مۆبایل پێویستن', error: true);
                        return;
                      }
                      if (email.isEmpty || !email.contains('@')) {
                        _showSnack('ئیمەیڵ پێویستە بۆ چوونە ژوورەوە', error: true);
                        return;
                      }
                      if (!isEdit && pass.isEmpty) {
                        _showSnack('وشەی نهێنی پێویستە', error: true);
                        return;
                      }
                      if (!isEdit && pass.length < 6) {
                        _showSnack('وشەی نهێنی لانیکەم ٦ پیت بێت', error: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final payload = <String, dynamic>{
                          'name': name,
                          'phone': phone,
                          'email': email,
                          'role': 'admin',
                          'is_active': isActive,
                          if (pass.isNotEmpty) 'password': pass,
                        };
                        if (isEdit) {
                          await widget.api.updateAdminStaff(existing['id'] as int, payload);
                        } else {
                          await widget.api.createAdminStaff(payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadAdminStaff();
                        _showSnack(
                          isEdit
                              ? 'هەژماری ئەدمین نوێکرایەوە ✅'
                              : 'هەژماری ئەدمین دروستکرا — دەتوانیت بە ئیمەیڵ و وشەی نهێنی بچیتە ژوورەوە ✅',
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        _showSnack(e.toString(), error: true);
                      }
                    },
              child: Text(tx(isEdit ? 'پاشەکەوتکردن' : 'دروستکردن')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveDeliveryAndPlatformSettings(String msg) async {
    try {
      Map<String, dynamic>? city;
      for (final c in _serviceCities) {
        if ((c['id'] as num?)?.toInt() == _legacyCityId ||
            c['name_ku']?.toString() == _selectedCity) {
          city = c;
          break;
        }
      }
      final lat = (city?['center_lat'] as num?)?.toDouble();
      final lng = (city?['center_lng'] as num?)?.toDouble();
      final radius = (city?['radius_km'] as num?)?.toInt() ??
          _distanceLabelToKm(_selectedDistance);
      final areaName = (city?['name_ku']?.toString() ?? _selectedCity).trim();

      final payload = <String, dynamic>{
        'default_delivery_fee': int.tryParse(_deliveryFeeCtrl.text.trim()) ?? 2500,
        'default_commission_rate': double.tryParse(_commissionCtrl.text.trim()) ?? 10.0,
        'working_hours': _hoursCtrl.text.trim(),
        'support_phone': _phoneCtrl.text.trim(),
        'whatsapp_number': _whatsappCtrl.text.trim(),
        'telegram_number': _telegramCtrl.text.trim(),
        'telegram_username': _telegramUserCtrl.text.trim().replaceAll('@', ''),
        'platform_name': _platformNameCtrl.text.trim(),
        'service_radius_km': radius,
        'service_area_name': areaName.isEmpty ? 'کەلار' : areaName,
      };
      // Only write lat/lng from the selected service city — never hardcode Kalar.
      if (lat != null && lng != null) {
        payload['service_center_lat'] = lat;
        payload['service_center_lng'] = lng;
      }
      await widget.api.updateSettings(payload);
      _showSaveFeedback('$msg و لە سێرڤەر پاشەکەوت کران ✅');
      widget.onChanged?.call();
    } catch (e) {
      _showSaveFeedback('$msg (لۆکاڵ)');
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _platformNameCtrl.dispose();
    _phoneCtrl.dispose();
    _whatsappCtrl.dispose();
    _telegramCtrl.dispose();
    _telegramUserCtrl.dispose();
    _emailCtrl.dispose();
    _hoursCtrl.dispose();
    _deliveryFeeCtrl.dispose();
    _commissionCtrl.dispose();
    _driverShareCtrl.dispose();
    _minOrderCtrl.dispose();
    _maxCodCtrl.dispose();
    _driverMinPayoutCtrl.dispose();
    _vendorMinPayoutCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  double get _cardPad => AdminBreakpoints.cardPadding(context);
  Color get _cardColor => AdminSurfaces.of(context).card;
  Color get _borderColor => AdminSurfaces.of(context).border;
  Color get _mutedFill => AdminSurfaces.of(context).mutedFill;

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(message)),
        backgroundColor: error ? RC.bg(Color(0xFFDC2626)) : RC.bg(Color(0xFF16A34A)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _showSaveFeedback(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: RC.fg(Colors.white), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tx(message),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        backgroundColor: RC.bg(Color(0xFFEA580C)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  bool get _isEmbeddedFullPageTab => _selectedSubTab >= 5;

  @override
  Widget build(BuildContext context) {
    final padH = AdminBreakpoints.pagePadH(context);
    return Directionality(
      textDirection: widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(padH, 16, padH, 0),
              child: _buildTopHeader(),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: padH),
              child: _buildSubTabsRow(),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _isEmbeddedFullPageTab
                  ? _buildActiveSubTabContent()
                  : SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(padH, 8, padH, 24),
                      child: _buildActiveSubTabContent(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadExcelBackup() async {
    if (_exportingExcel) return;
    setState(() => _exportingExcel = true);
    try {
      final name = await ExcelBackupService(widget.api).downloadFullBackup();
      if (!mounted) return;
      _showSaveFeedback('${AppStrings.tr('excel_backup_done', widget.lang)}: $name');
      await _loadStoredBackups();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tx('${AppStrings.tr('excel_backup_failed', widget.lang)}: $e')),
          backgroundColor: RC.bg(Color(0xFFDC2626)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingExcel = false);
    }
  }

  Future<void> _downloadStoredBackup(String fileName) async {
    if (_downloadingBackupFile != null) return;
    setState(() => _downloadingBackupFile = fileName);
    try {
      final name = await ExcelBackupService(widget.api).downloadStoredBackup(fileName);
      if (!mounted) return;
      _showSaveFeedback('${AppStrings.tr('excel_backup_done', widget.lang)}: $name');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tx('${AppStrings.tr('excel_backup_failed', widget.lang)}: $e')),
          backgroundColor: RC.bg(Color(0xFFDC2626)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _downloadingBackupFile = null);
    }
  }

  Widget _buildExcelBackupCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(_cardPad),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFFFEDD5))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < AdminBreakpoints.phone;
              final textCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.tr('excel_backup_title', widget.lang),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.tr('excel_backup_subtitle', widget.lang),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: RC.fg(Color(0xFF64748B)),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              );
              final button = ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: RC.bg(Color(0xFFEA580C)),
                  foregroundColor: RC.fg(Colors.white),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _exportingExcel ? null : _downloadExcelBackup,
                icon: _exportingExcel
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.table_view_rounded, size: 18),
                label: Text(
                  tx(_exportingExcel
                      ? AppStrings.tr('excel_backup_working', widget.lang)
                      : AppStrings.tr('excel_backup_button', widget.lang)),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              );
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    textCol,
                    const SizedBox(height: 14),
                    button,
                  ],
                );
              }
              return Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: RC.bg(Color(0xFFFFEDD5)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.backup_table_rounded, color: RC.fg(Color(0xFFEA580C)), size: 26),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: textCol),
                  const SizedBox(width: 16),
                  button,
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: RC.bg(Color(0xFFFFEDD5))),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.tr('excel_backup_auto_title', widget.lang),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppStrings.tr('excel_backup_auto_hint', widget.lang),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: RC.fg(Color(0xFF64748B)),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _loadingBackups ? null : _loadStoredBackups,
                icon: _loadingBackups
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 16),
                label: Text(AppStrings.tr('excel_backup_refresh', widget.lang)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            AppStrings.tr('excel_backup_recent', widget.lang),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: RC.fg(Color(0xFF9A3412)),
            ),
          ),
          const SizedBox(height: 8),
          if (_loadingBackups && _storedBackups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_storedBackups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                AppStrings.tr('excel_backup_empty', widget.lang),
                style: TextStyle(
                  fontSize: 12.5,
                  color: RC.fg(Color(0xFF94A3B8)),
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            ..._storedBackups.take(12).map((item) {
              final file = item['file']?.toString() ?? '';
              final type = item['type']?.toString() ?? '';
              final size = int.tryParse(item['size']?.toString() ?? '') ?? 0;
              final modified = ExcelBackupService.formatModified(item['modified_at']?.toString());
              final busy = _downloadingBackupFile == file;
              final badge = Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFEA580C)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tx(type.toUpperCase()),
                  style: TextStyle(
                    color: RC.fg(Colors.white),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              );
              final fileInfo = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx(file),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    tx('$modified · ${ExcelBackupService.formatBytes(size)}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: RC.fg(Color(0xFF64748B)),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              );
              final dlBtn = TextButton(
                onPressed: busy || file.isEmpty ? null : () => _downloadStoredBackup(file),
                child: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(AppStrings.tr('excel_backup_download_file', widget.lang)),
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LayoutBuilder(
                  builder: (context, rowC) {
                    final compact = rowC.maxWidth < 460;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: RC.bg(Color(0xFFFFF7ED)),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: RC.bg(Color(0xFFFFEDD5))),
                      ),
                      child: compact
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    badge,
                                    const SizedBox(width: 10),
                                    Expanded(child: fileInfo),
                                  ],
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: dlBtn,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                badge,
                                const SizedBox(width: 10),
                                Expanded(child: fileInfo),
                                dlBtn,
                              ],
                            ),
                    );
                  },
                ),
              );
            }),
        ],
      ),
    );
  }
}
