import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../map/rega_standard_map.dart';
import '../widgets/common_widgets.dart';
import 'drivers_screen.dart';
import 'orders_screen.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
class DeliveryPartScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;
  final VoidCallback? onDataChanged;

  const DeliveryPartScreen({
    super.key,
    required this.api,
    required this.lang,
    this.onDataChanged,
  });

  @override
  State<DeliveryPartScreen> createState() => _DeliveryPartScreenState();
}

class _DeliveryPartScreenState extends State<DeliveryPartScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final GlobalKey<RegaStandardMapState> _regaMapKey = GlobalKey();
  static const LatLng _hubMapCenter = LatLng(34.6295, 45.3159);
  Timer? _radarOneSecondTimer;
  Timer? _hubRefreshTimer;

  bool _loading = true;
  String? _error;
  int _radarTicks = 0;

  Map<String, dynamic> _kpis = {};
  List<dynamic> _drivers = [];
  List<dynamic> _dispatchQueue = [];
  List<dynamic> _radarDrivers = [];
  List<dynamic> _radarSessions = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _load();
    _fetchLiveRadarTick();
    _radarOneSecondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_tabController.index == 0) {
        _fetchLiveRadarTick();
      }
    });
    _hubRefreshTimer = Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _radarOneSecondTimer?.cancel();
    _hubRefreshTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _syncHubLiveMapAnnotations() async {}

  (List<Polyline>, List<Marker>) _buildHubMapLayers() {
    final polylines = <Polyline>[];
    final markers = <Marker>[];

    Marker pin({
      required LatLng point,
      required IconData icon,
      required Color color,
      required String label,
    }) {
      return Marker(
        point: point,
        width: 110,
        height: 68,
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
                tx(label),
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
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.2),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 17),
            ),
          ],
        ),
      );
    }

    for (final s in _radarSessions) {
      final m = s as Map<String, dynamic>;
      final rawPoly = m['route_polyline'] as List<dynamic>? ?? [];
      final pts = <LatLng>[];
      for (final p in rawPoly) {
        if (p is List && p.length >= 2) {
          pts.add(LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()));
        }
      }
      final sLat = (m['store_lat'] as num?)?.toDouble() ?? 34.6295;
      final sLng = (m['store_lng'] as num?)?.toDouble() ?? 45.3159;
      final cLat = (m['customer_lat'] as num?)?.toDouble() ?? 34.6345;
      final cLng = (m['customer_lng'] as num?)?.toDouble() ?? 45.3220;
      final dLat = (m['driver_lat'] as num?)?.toDouble() ?? 34.6315;
      final dLng = (m['driver_lng'] as num?)?.toDouble() ?? 45.3185;
      final eta = (m['eta_seconds'] as num?)?.toInt() ?? 0;
      final orderRef = m['order_ref']?.toString() ?? '';

      final linePts = pts.length >= 2
          ? pts
          : [LatLng(sLat, sLng), LatLng(dLat, dLng), LatLng(cLat, cLng)];
      polylines.add(
        Polyline(
          points: linePts,
          color: const Color(0xFF16A34A),
          strokeWidth: 4.5,
          borderColor: const Color(0xFF064E3B),
          borderStrokeWidth: 1.5,
        ),
      );

      markers.add(
        pin(
          point: LatLng(sLat, sLng),
          icon: Icons.storefront_rounded,
          color: const Color(0xFFEA580C),
          label: 'فرۆشگا',
        ),
      );
      markers.add(
        pin(
          point: LatLng(cLat, cLng),
          icon: Icons.home_rounded,
          color: const Color(0xFF0284C7),
          label: 'کڕیار',
        ),
      );
      markers.add(
        pin(
          point: LatLng(dLat, dLng),
          icon: Icons.two_wheeler_rounded,
          color: const Color(0xFF16A34A),
          label: '$orderRef • ${_fmtMmSs(eta)}',
        ),
      );
    }

    for (final d in _radarDrivers) {
      final dm = d as Map<String, dynamic>;
      if (dm['is_online'] != true) continue;
      final lat = (dm['current_lat'] as num?)?.toDouble() ??
          (dm['lat'] as num?)?.toDouble();
      final lng = (dm['current_lng'] as num?)?.toDouble() ??
          (dm['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      final label =
          (dm['name'] ?? dm['driver_code'] ?? 'کاپتن').toString();
      markers.add(
        pin(
          point: LatLng(lat, lng),
          icon: Icons.two_wheeler_rounded,
          color: const Color(0xFF00B34B),
          label: label,
        ),
      );
    }

    return (polylines, markers);
  }

  Future<void> _fetchLiveRadarTick() async {
    try {
      final radar = await widget.api.getLiveRadar();
      if (!mounted) return;
      setState(() {
        _radarTicks += 1;
        _radarDrivers = radar['drivers'] as List<dynamic>? ?? [];
        _radarSessions = radar['live_sessions'] as List<dynamic>? ?? [];
      });
      _syncHubLiveMapAnnotations();
    } catch (_) {}
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final hubs = await widget.api.getEcosystemHubs();
      final dp = hubs['delivery_part'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      setState(() {
        _kpis = dp['kpis'] as Map<String, dynamic>? ?? {};
        _drivers = dp['drivers'] as List<dynamic>? ?? [];
        _dispatchQueue = dp['dispatch_queue'] as List<dynamic>? ?? [];
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(msg)),
        backgroundColor: error ? RegaColors.crimson : RegaColors.emeraldDark,
      ),
    );
  }

  void _showAssignDriverDialog(Map<String, dynamic> order) {
    if (_drivers.isEmpty) {
      _showSnack('هیچ شۆفێرێک بەردەست نییە', error: true);
      return;
    }
    final drivers = _drivers.map((e) => Map<String, dynamic>.from(e as Map)).toList()
      ..sort((a, b) {
        final ao = a['is_online'] == true ? 0 : 1;
        final bo = b['is_online'] == true ? 0 : 1;
        return ao.compareTo(bo);
      });
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tx('دیاریکردنی ماتۆرسوار بۆ ${order['order_number']}'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: SizedBox(
          width: AdminBreakpoints.dialogWidth(ctx, max: 460),
          height: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 420),
          child: ListView.separated(
            itemCount: drivers.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final dp = drivers[idx];
              final u = dp['user'] as Map<String, dynamic>? ?? {};
              final online = dp['is_online'] == true;
              final userId = (u['id'] as num?)?.toInt() ?? (dp['user_id'] as num?)?.toInt();
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.two_wheeler_rounded, color: online ? RegaColors.emeraldDark : RC.bg(Colors.grey)),
                title: Text(
                  tx('${u['name'] ?? dp['name'] ?? ''} (${dp['driver_code'] ?? ''})'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  tx('${online ? 'ئۆنلاین' : 'ئۆفلاین'} • ${u['phone'] ?? dp['phone'] ?? ''}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: RegaColors.emeraldDark,
                    foregroundColor: RC.fg(Colors.white),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 34),
                  ),
                  onPressed: userId == null
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          try {
                            await widget.api.assignDriver(order['id'] as int, userId);
                            _showSnack('ماتۆرسوار دیاریکرا ✅');
                            widget.onDataChanged?.call();
                            _load(silent: true);
                          } catch (e) {
                            _showSnack(e.toString(), error: true);
                          }
                        },
                  child: Text(tx(online ? 'پێدان' : 'دیاریکردن')),
                ),
              );
            },
          ),
        ),
        actions: [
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

  Future<void> _completeDelivery(Map<String, dynamic> order) async {
    try {
      await widget.api.verifyDeliveryPin(order['id'] as int);
      _showSnack('گەیاندن تەواوکرا و حسابەکان لە PostgreSQL یەکلاکرانەوە ✅');
      widget.onDataChanged?.call();
      _load(silent: true);
    } catch (e) {
      _showSnack(e.toString(), error: true);
    }
  }

  void _showSettleDriverCodDialog(Map<String, dynamic> driverProfile) {
    final cashHeld = (driverProfile['cash_collected_hand'] as num?)?.toInt() ?? 0;
    final amountCtrl = TextEditingController(text: cashHeld > 0 ? '$cashHeld' : '10000');
    final noteCtrl = TextEditingController(
      text: tx('وەرگرتنەوەی پارەی کاشی کۆکراوە (COD) لە شۆفێر ${driverProfile['user']?['name'] ?? ''}'),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        title: Text(
          tx('پاکتاوکردنی کاشی شۆفێر — ${driverProfile['user']?['name'] ?? ''}'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: SizedBox(
          width: AdminBreakpoints.dialogWidth(ctx, max: 420),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 420),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: tx('بڕی کاشی وەرگیراوە لە شۆفێر (د.ع) *')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(labelText: tx('تێبینی ژمێریاری')),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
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
          ElevatedButton(
            onPressed: () async {
              final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
              if (amount <= 0) return;
              Navigator.pop(ctx);
              try {
                await widget.api.createPayout({
                  'recipient_type': 'driver_cod_settlement',
                  'user_id': driverProfile['user_id'],
                  'amount': amount,
                  'payment_method': 'cash',
                  'status': 'completed',
                  'notes': noteCtrl.text.trim(),
                });
                _showSnack('پاکتاوی کاشی شۆفێر (COD) بە سەرکەوتوویی تۆمارکرا ✅');
                _load(silent: true);
              } catch (e) {
                _showSnack(e.toString(), error: true);
              }
            },
            child: Text(tx('وەرگرتن و تۆمارکردن')),
          ),
        ],
      ),
    );
  }

  void _showEditDeliveryOrderDialog(Map<String, dynamic> order) {
    final nameCtrl = TextEditingController(text: order['customer_name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(
      text: IraqPhoneFormatter.format(order['customer_phone']?.toString() ?? ''),
    );
    final addressCtrl = TextEditingController(text: order['delivery_address']?.toString() ?? '');
    final feeCtrl = TextEditingController(text: (order['delivery_fee'] ?? 2500).toString());
    final notesCtrl = TextEditingController(text: order['customer_notes']?.toString() ?? '');
    String status = order['status']?.toString() ?? 'pending';

    int? selectedDriverUserId = (order['driver'] != null && order['driver']['id'] != null)
        ? (order['driver']['id'] as int)
        : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
          actionsOverflowButtonSpacing: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: RegaColors.emeraldDark.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.delivery_dining_rounded, color: RegaColors.emeraldDark, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx('دەستکاریکردنی بەشی گەیاندن — ${order['order_number']}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      tx('گۆڕینی شۆفێر، ناونیشان، تێچووی گەیاندن و باری داواکاری'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: RC.fg(Colors.grey)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: AdminBreakpoints.dialogWidth(ctx, max: 520),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 540),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tx('١. شۆفێری دیاریکراو و باری گەیاندن'), style: TextStyle(fontWeight: FontWeight.w900, color: RegaColors.emeraldDark)),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: selectedDriverUserId,
                      decoration: InputDecoration(
                        labelText: tx('شۆفێری ماتۆڕسکیل'),
                        prefixIcon: const Icon(Icons.two_wheeler_rounded, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            tx('بەبێ شۆفێر (دیاری نەکراوە)'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ..._drivers.map((d) {
                          final m = d as Map<String, dynamic>;
                          final online = m['is_online'] == true ? 'ئۆنلاین' : 'ئۆفلاین';
                          return DropdownMenuItem<int?>(
                            value: m['user_id'] as int?,
                            child: Text(
                              tx('${m['user']?['name'] ?? ''} (${m['driver_code']}) — $online'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }),
                      ],
                      onChanged: (v) => setDialogState(() => selectedDriverUserId = v),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: status,
                      decoration: InputDecoration(
                        labelText: AppStrings.tr('delivery_status', widget.lang),
                        prefixIcon: const Icon(Icons.timeline_rounded, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: [
                        for (final s in const [
                          'pending',
                          'accepted',
                          'preparing',
                          'ready',
                          'picked_up',
                          'on_the_way',
                          'arrived_customer',
                          'delivered',
                          'cancelled',
                        ])
                          DropdownMenuItem(
                            value: s,
                            child: Text(
                              tx(AppStrings.statusLabel(s == 'accepted' ? 'approved' : s, widget.lang)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setDialogState(() => status = v ?? 'pending'),
                    ),
                    const SizedBox(height: 18),
                    Text(tx('٢. زانیاری کڕیار و ناونیشانی گەیاندن'), style: TextStyle(fontWeight: FontWeight.w900, color: RegaColors.emeraldDark)),
                    const SizedBox(height: 10),
                    ResponsiveFormRow(
                      breakpoint: 460,
                      first: TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: tx('ناوی کڕیار'),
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
                          labelText: tx('ژمارەی مۆبایلی کڕیار'),
                          hintText: txn(IraqPhoneFormatter.hint),
                          prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: addressCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ناونیشانی تەواوی گەیاندن (گەڕەک / کۆڵان / شوێن)'),
                        prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(tx('٣. تێچووی دلیڤەری'), style: TextStyle(fontWeight: FontWeight.w900, color: RegaColors.emeraldDark)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: feeCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tx('نرخی گەیاندن (د.ع)'),
                        prefixIcon: const Icon(Icons.monetization_on_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: tx('تێبینی و ڕێنمایی تایبەت بۆ شۆفێر'),
                        prefixIcon: const Icon(Icons.note_alt_outlined, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tx('پاشگەزبوونەوە'), style: TextStyle(color: RC.fg(Colors.grey))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: RegaColors.emeraldDark,
                foregroundColor: RC.fg(Colors.white),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                final orderId = order['id'] as int;
                try {
                  // 1. If driver changed or selected
                  if (selectedDriverUserId != null &&
                      (order['driver'] == null || order['driver']['id'] != selectedDriverUserId)) {
                    await widget.api.assignDriver(orderId, selectedDriverUserId!);
                  }

                  // 2. Update order delivery details
                  final parsedFee = int.tryParse(feeCtrl.text.trim()) ?? (order['delivery_fee'] as int? ?? 2500);
                  await widget.api.updateOrder(orderId, {
                    'customer_name': nameCtrl.text.trim(),
                    'customer_phone': phoneCtrl.text.trim(),
                    'delivery_address': addressCtrl.text.trim(),
                    'delivery_fee': parsedFee,
                    'status': status,
                    'customer_notes': notesCtrl.text.trim(),
                  });

                  _showSnack('هەموو بەشەکانی گەیاندنی داواکاری ${order['order_number']} بە سەرکەوتوویی نوێکرانەوە ✅');
                  widget.onDataChanged?.call();
                  _load(silent: true);
                } catch (e) {
                  _showSnack('هەڵە لە نوێکردنەوە: $e', error: true);
                }
              },
              child: Text(tx('پاشەکەوتکردنی هەموو گۆڕانکارییەکان')),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickDeliverySettingsDialog() async {
    int fee = 2500;
    String hours = '09:00 - 23:00';
    String phone = '0750 000 0000';
    String hotline = '0750 999 8877';

    try {
      final s = await widget.api.getSettings();
      final data = s['data'] as Map<String, dynamic>? ?? {};
      if (data.containsKey('default_delivery_fee')) {
        fee = int.tryParse(data['default_delivery_fee'].toString()) ?? 2500;
      }
      if (data.containsKey('working_hours')) {
        hours = data['working_hours'].toString();
      }
      if (data.containsKey('support_phone')) {
        phone = data['support_phone'].toString();
      }
      if (data.containsKey('driver_hotline')) {
        hotline = data['driver_hotline'].toString();
      }
    } catch (_) {}

    final feeCtrl = TextEditingController(text: fee.toString());
    final hoursCtrl = TextEditingController(text: hours);
    final phoneCtrl = TextEditingController(text: phone);
    final hotlineCtrl = TextEditingController(text: hotline);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: RegaColors.emeraldDark.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tune_rounded, color: RegaColors.emeraldDark, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tx('ڕێکخستنی بنەڕەتی گەیاندن (Global Delivery Settings)'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: AdminBreakpoints.dialogWidth(ctx, max: 440),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 500),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: feeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: tx('نرخی گەیاندنی ماتۆرسوار (د.ع) *'),
                      prefixIcon: const Icon(Icons.two_wheeler_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  StatefulBuilder(
                    builder: (ctx2, setChipState) {
                      const presets = [1000, 1500, 2000, 2500, 3000];
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: presets.map((p) {
                          final selected = feeCtrl.text.trim() == p.toString();
                          return ChoiceChip(
                            label: Text(tx('$p د.ع')),
                            selected: selected,
                            onSelected: (_) {
                              feeCtrl.text = p.toString();
                              setChipState(() {});
                            },
                          );
                        }).toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: hoursCtrl,
                    decoration: InputDecoration(
                      labelText: tx('کاتژمێری کارکردنی گەیاندن (نموونە: 09:00 - 23:00)'),
                      prefixIcon: const Icon(Icons.access_time_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: hotlineCtrl,
                    decoration: InputDecoration(
                      labelText: tx('هێڵی گەرمی پەیوەندی شۆفێران (Driver Hotline)'),
                      prefixIcon: const Icon(Icons.phone_in_talk_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: phoneCtrl,
                    decoration: InputDecoration(
                      labelText: tx('ژمارەی مۆبایلی پاڵپشتی ناوەند'),
                      prefixIcon: const Icon(Icons.headset_mic_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tx('پاشگەزبوونەوە'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RegaColors.emeraldDark,
              foregroundColor: RC.fg(Colors.white),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await widget.api.updateSettings({
                  'default_delivery_fee': int.tryParse(feeCtrl.text.trim()) ?? 2500,
                  'working_hours': hoursCtrl.text.trim(),
                  'driver_hotline': hotlineCtrl.text.trim(),
                  'support_phone': phoneCtrl.text.trim(),
                });
                _showSnack('ڕێکخستنەکانی گەیاندن بە سەرکەوتوویی نوێکرانەوە ✅');
                _load(silent: true);
              } catch (e) {
                _showSnack('هەڵە لە پاشەکەوتکردن: $e', error: true);
              }
            },
            child: Text(tx('پاشەکەوتکردنی ڕێکخستنەکان'), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  String _fmtMmSs(int sec) {
    final s = sec < 0 ? 0 : sec;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final r = (s % 60).toString().padLeft(2, '0');
    return '$m:$r';
  }

  Widget _buildHubTab(String label, bool compact) {
    return Tab(
      height: compact ? 40 : null,
      text: label,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = MediaQuery.sizeOf(context).height;
        final padH = AdminBreakpoints.pagePadH(context);
        final isPhone = w < AdminBreakpoints.phone;
        final isShort = h < 640;
        final isCompactBanner = isPhone || isShort;
        final stackHeader = w < 860;
        final btnPadding = isPhone
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : null;

        final titleRow = Row(
          children: [
            Container(
              padding: EdgeInsets.all(isPhone ? 8 : 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.two_wheeler_rounded, color: Colors.white, size: isPhone ? 22 : 26),
            ),
            SizedBox(width: isPhone ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx('بەشی گەیاندن و شۆفێران (REGA Delivery & Fleet Hub)'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: isPhone ? 15.5 : 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        final actionsWrap = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: RC.fg(const Color(0xFF047857)),
                padding: btnPadding,
              ),
              onPressed: () => _showQuickDeliverySettingsDialog(),
              child: Text(
                tx('ڕێکخستنی نرخی گەیاندن'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: RC.fg(const Color(0xFF047857)),
                padding: btnPadding,
              ),
              onPressed: () => _tabController.animateTo(1),
              child: Text(
                tx('زیادکردنی شۆفێر'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                foregroundColor: Colors.white,
                padding: btnPadding,
              ),
              onPressed: () {
                _load();
                _fetchLiveRadarTick();
              },
              icon: const Icon(Icons.radar_rounded, size: 18),
              label: Text(
                tx(isPhone
                    ? 'LIVE #$_radarTicks (${_kpis['online_drivers'] ?? 0})'
                    : 'LIVE 1s • تیک #$_radarTicks (${_kpis['online_drivers'] ?? 0} شۆفێری ئۆنلاین)'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );

        return Column(
          children: [
            // Delivery Hub Header Banner
            Container(
              width: double.infinity,
              margin: EdgeInsets.fromLTRB(padH, isCompactBanner ? 8 : 18, padH, 0),
              padding: isCompactBanner
                  ? const EdgeInsets.fromLTRB(12, 10, 12, 6)
                  : const EdgeInsets.fromLTRB(22, 18, 22, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [RC.bg(Color(0xFF059669)), RC.bg(Color(0xFF047857))],
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                ),
                borderRadius: BorderRadius.circular(isCompactBanner ? 16 : 22),
                boxShadow: [
                  BoxShadow(
                    color: RegaColors.emerald.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stackHeader) ...[
                    titleRow,
                    SizedBox(height: isCompactBanner ? 8 : 12),
                    actionsWrap,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 12),
                        Flexible(child: actionsWrap),
                      ],
                    ),
                  SizedBox(height: isCompactBanner ? 8 : 14),
                  TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicatorColor: RC.bg(Colors.white),
                    indicatorWeight: 3.5,
                    labelColor: RC.fg(Colors.white),
                    unselectedLabelColor: RC.fg(Colors.white70),
                    labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                    dividerColor: Colors.transparent,
                    tabs: [
                      _buildHubTab(tx('نەخشەی ١ چرکەیی و ناردن (${_dispatchQueue.length})'), isCompactBanner),
                      _buildHubTab(tx('شۆفێران و بەڵگەنامەی KYC'), isCompactBanner),
                      _buildHubTab(tx('هەموو گەیاندنەکان'), isCompactBanner),
                      _buildHubTab(tx('باڵانسی کاش (COD) و حەواڵە'), isCompactBanner),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: isCompactBanner ? 6 : 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ErrorRetryView(message: _error!, onRetry: _load)
                      : TabBarView(
                          controller: _tabController,
                          children: [
                            _buildLiveMapAndDispatchTab(),
                            DriversScreen(api: widget.api, lang: widget.lang),
                            OrdersScreen(
                              api: widget.api,
                              lang: widget.lang,
                              onOrderChanged: () {
                                widget.onDataChanged?.call();
                                _load(silent: true);
                              },
                            ),
                            _buildDriverCodAndEarningsTab(),
                          ],
                        ),
            ),
          ],
        );
      },
    );
  }

  List<Map<String, dynamic>> _sortedRadarDrivers() {
    final list = _radarDrivers.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    list.sort((a, b) {
      final ao = a['is_online'] == true ? 0 : 1;
      final bo = b['is_online'] == true ? 0 : 1;
      return ao.compareTo(bo);
    });
    return list;
  }

  String? _activeOrderRefForDriver(Map<String, dynamic> dm) {
    final userId = dm['user_id'];
    final driverId = dm['id'];
    for (final raw in _radarSessions) {
      final s = raw as Map<String, dynamic>;
      final ref = (s['order_ref'] ?? s['order_number'] ?? '').toString();
      if (ref.isEmpty) continue;
      final drv = s['driver'] as Map<String, dynamic>?;
      if (drv != null) {
        if (drv['id'] == userId ||
            drv['user_id'] == userId ||
            drv['driver_profile_id'] == driverId) {
          return ref;
        }
      }
      if (s['driver_id'] == driverId || s['driver_user_id'] == userId) {
        return ref;
      }
    }
    return null;
  }

  String _formatDriverLastPing(Map<String, dynamic> dm) {
    final raw = dm['last_ping_at']?.toString();
    if (raw == null || raw.isEmpty) return '';
    try {
      final dt = DateTime.parse(raw).toLocal();
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return tx('دوایین نوێکردنەوە: $h:$m');
    } catch (_) {
      return '';
    }
  }

  Widget _driverPresenceChip(bool online, AdminSurfaces surfaces) {
    final fg = online ? RegaColors.emeraldDark : surfaces.textTertiary;
    final bg = online ? surfaces.successSoft : surfaces.chipFill;
  return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
      ),
      child: Text(
        tx(online ? AppStrings.tr('active', widget.lang) : AppStrings.tr('inactive', widget.lang)),
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }

  Widget _liveMapToolbarChip({
    required String label,
    required VoidCallback? onTap,
    bool busy = false,
    IconData? icon,
  }) {
    return Material(
      color: AdminSurfaces.of(context).elevated.withValues(alpha: 0.94),
      elevation: 0,
      shadowColor: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AdminSurfaces.of(context).hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (icon != null) ...[
                Icon(icon, size: 16, color: AdminSurfaces.of(context).textSecondary),
                const SizedBox(width: 6),
              ],
              Text(
                tx(label),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AdminSurfaces.of(context).textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _focusDriverOnMap(Map<String, dynamic> dm) async {
    final lat = (dm['current_lat'] as num?)?.toDouble() ?? (dm['lat'] as num?)?.toDouble();
    final lng = (dm['current_lng'] as num?)?.toDouble() ?? (dm['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    await _regaMapKey.currentState?.moveTo(LatLng(lat, lng), zoom: 16.2);
  }

  Future<void> _fitHubMapToMarkers() async {
    final points = <LatLng>[];
    for (final raw in _radarSessions) {
      final s = raw as Map<String, dynamic>;
      for (final key in ['store_lat', 'customer_lat', 'driver_lat']) {
        final lat = (s[key] as num?)?.toDouble();
        final lngKey = key.replaceAll('lat', 'lng');
        final lng = (s[lngKey] as num?)?.toDouble();
        if (lat != null && lng != null) points.add(LatLng(lat, lng));
      }
    }
    for (final raw in _radarDrivers) {
      final d = raw as Map<String, dynamic>;
      final lat = (d['current_lat'] as num?)?.toDouble() ?? (d['lat'] as num?)?.toDouble();
      final lng = (d['current_lng'] as num?)?.toDouble() ?? (d['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) points.add(LatLng(lat, lng));
    }
    if (points.isEmpty) {
      await _regaMapKey.currentState?.moveTo(_hubMapCenter, zoom: 14.5);
      return;
    }
    await _regaMapKey.currentState?.fitPoints(points);
  }

  Widget _buildLiveDriverTile(Map<String, dynamic> dm, AdminSurfaces surfaces) {
    final user = dm['user'] as Map<String, dynamic>? ?? const {};
    final online = dm['is_online'] == true;
    final name = (user['name'] ?? dm['name'] ?? '').toString();
    final code = (dm['driver_code'] ?? dm['code'] ?? '').toString();
    final orderRef = _activeOrderRefForDriver(dm);
    final lastPing = _formatDriverLastPing(dm);
    final hasGps = (dm['current_lat'] ?? dm['lat']) != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: hasGps ? () => _focusDriverOnMap(dm) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(name.isEmpty ? code : name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: surfaces.textPrimary,
                          ),
                        ),
                        if (code.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            tx(code),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: surfaces.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _driverPresenceChip(online, surfaces),
                ],
              ),
              if (orderRef != null && orderRef.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  tx('داواکاری: $orderRef'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: RegaColors.orange,
                  ),
                ),
              ],
              if (lastPing.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  tx(lastPing),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: surfaces.textTertiary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDispatchQueueTile(Map<String, dynamic> o, AdminSurfaces surfaces) {
    final status = o['status']?.toString() ?? 'pending';
    final hasDriver = o['driver'] != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surfaces.mutedFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaces.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('${o['order_number']}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, color: surfaces.textPrimary),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: status, lang: widget.lang),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tx('${o['store']?['name_ku'] ?? '-'} → ${o['customer_name'] ?? '-'}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
          ),
          const SizedBox(height: 3),
          Text(
            tx('شۆفێر: ${o['driver']?['name'] ?? 'دیاری نەکراوە'}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: surfaces.textTertiary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: RegaColors.emeraldDark,
                  side: const BorderSide(color: RegaColors.emeraldDark, width: 1.1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _showEditDeliveryOrderDialog(o),
                child: Text(
                  tx('دەستکاریکردنی هەموو بەشەکانی گەیاندن'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _showAssignDriverDialog(o),
                child: Text(tx(hasDriver ? 'گۆڕینی شۆفێر' : 'ناردنی شۆفێر')),
              ),
              if (hasDriver && (status == 'preparing' || status == 'ready'))
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await widget.api.updateOrderStatus(o['id'] as int, 'picked_up');
                    _load(silent: true);
                  },
                  child: Text(tx('کاڵا هەڵگیرا (Picked up)')),
                ),
              if (hasDriver && status != 'on_the_way' && status != 'arrived_customer' && status != 'delivered')
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await widget.api.updateOrderStatus(o['id'] as int, 'on_the_way');
                    _load(silent: true);
                  },
                  child: Text(tx('بەڕێکەوت بۆ کڕیار')),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: RegaColors.emeraldDark,
                  foregroundColor: RC.fg(Colors.white),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _completeDelivery(o),
                child: Text(tx('تەواوکردنی گەیاندن')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveTrackingSidePanel({
    required AdminSurfaces surfaces,
    required bool expandVertically,
    ScrollController? scrollController,
    bool sheetChrome = false,
  }) {
    final drivers = _sortedRadarDrivers();
    final onlineCount = drivers.where((d) => d['is_online'] == true).length;

    final driverSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tx('شۆفێرانی زیندوو ($onlineCount)'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: surfaces.textPrimary),
                ),
              ),
              Text(
                tx('تیک #$_radarTicks'),
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: surfaces.textTertiary),
              ),
            ],
          ),
        ),
        if (drivers.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Text(
              tx('هیچ شۆفێرێک لە ڕاداردا نییە'),
              style: TextStyle(color: surfaces.textSecondary, fontSize: 12.5),
            ),
          )
        else
          ...drivers.map(
            (d) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildLiveDriverTile(d, surfaces),
                Divider(height: 1, color: surfaces.hairline),
              ],
            ),
          ),
      ],
    );

    final dispatchSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tx('ڕیزی ناردن و گەیاندن (${_dispatchQueue.length})'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: surfaces.textPrimary),
                ),
              ),
              Text(
                tx('بێ شۆفێر: ${_kpis['unassigned_ready_orders'] ?? 0}'),
                style: const TextStyle(color: RegaColors.orange, fontWeight: FontWeight.w800, fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (_dispatchQueue.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
            child: Text(
              tx('هیچ گەیاندنێکی چالاک لەم چرکەیەدا نییە'),
              style: TextStyle(color: surfaces.textSecondary, fontSize: 12.5),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
            child: Column(
              children: [
                for (var i = 0; i < _dispatchQueue.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _buildDispatchQueueTile(_dispatchQueue[i] as Map<String, dynamic>, surfaces),
                ],
              ],
            ),
          ),
      ],
    );

    final body = ListView(
      controller: scrollController,
      padding: EdgeInsets.zero,
      physics: expandVertically ? null : const NeverScrollableScrollPhysics(),
      shrinkWrap: !expandVertically,
      children: [
        driverSection,
        Divider(height: 1, thickness: 1, color: surfaces.border),
        dispatchSection,
      ],
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: sheetChrome
          ? BoxDecoration(
              color: surfaces.card,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              border: Border.all(color: surfaces.hairline),
              boxShadow: [
                BoxShadow(
                  color: surfaces.shadow,
                  blurRadius: 14,
                  offset: const Offset(0, -4),
                ),
              ],
            )
          : surfaces.cardDecoration(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sheetChrome)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: surfaces.textTertiary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          if (expandVertically) Expanded(child: body) else body,
        ],
      ),
    );
  }

  Widget _buildLiveMapStack({
    required List<Polyline> polylines,
    required List<Marker> markers,
    required bool isPhone,
  }) {
    final surfaces = AdminSurfaces.of(context);
    final onlineCount = _sortedRadarDrivers().where((d) => d['is_online'] == true).length;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RegaStandardMap(
            key: _regaMapKey,
            center: _hubMapCenter,
            zoom: 14.5,
            showCustomerControls: true,
            topControlsOffset: isPhone ? 54 : 58,
            bottomControlsOffset: 20,
            polylines: polylines,
            markers: markers,
          ),
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _liveMapToolbarChip(
                        label: 'LIVE • $onlineCount ${AppStrings.tr('active', widget.lang)}',
                        onTap: null,
                      ),
                      _liveMapToolbarChip(
                        label: '#$_radarTicks',
                        onTap: null,
                      ),
                    ],
                  ),
                ),
                _liveMapToolbarChip(
                  label: 'نوێکردنەوە',
                  icon: Icons.refresh_rounded,
                  onTap: () {
                    _fetchLiveRadarTick();
                    _load(silent: true);
                  },
                ),
                const SizedBox(width: 6),
                _liveMapToolbarChip(
                  label: 'گونجاندن',
                  icon: Icons.crop_free_rounded,
                  onTap: _fitHubMapToMarkers,
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    surfaces.shadow.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
              child: const SizedBox(height: 28),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveMapAndDispatchTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final surfaces = AdminSurfaces.of(context);
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final padH = AdminBreakpoints.pagePadH(context);
        final isPhone = w < AdminBreakpoints.phone;
        final isWide = w >= AdminBreakpoints.tablet && h >= 520;

        final (hubPolylines, hubMarkers) = _buildHubMapLayers();
        final mapStack = _buildLiveMapStack(
          polylines: hubPolylines,
          markers: hubMarkers,
          isPhone: isPhone,
        );

        final sidePanel = _buildLiveTrackingSidePanel(
          surfaces: surfaces,
          expandVertically: isWide,
        );

        if (isWide) {
          return Padding(
            padding: EdgeInsets.fromLTRB(padH, 6, padH, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 7,
                  child: DecoratedBox(
                    decoration: surfaces.cardDecoration(radius: 16),
                    child: mapStack,
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: math.min(400.0, w * 0.34),
                  child: sidePanel,
                ),
              ],
            ),
          );
        }

        if (isPhone) {
          return Padding(
            padding: EdgeInsets.fromLTRB(padH, 6, padH, 8),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: surfaces.cardDecoration(radius: 16),
                    child: mapStack,
                  ),
                ),
                DraggableScrollableSheet(
                  initialChildSize: 0.30,
                  minChildSize: 0.22,
                  maxChildSize: 0.86,
                  builder: (ctx, scrollController) {
                    return _buildLiveTrackingSidePanel(
                      surfaces: surfaces,
                      expandVertically: true,
                      scrollController: scrollController,
                      sheetChrome: true,
                    );
                  },
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(padH, 6, padH, 20),
          child: Column(
            children: [
              Expanded(
                flex: 11,
                child: DecoratedBox(
                  decoration: surfaces.cardDecoration(radius: 16),
                  child: mapStack,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                flex: 9,
                child: sidePanel,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDriverCodAndEarningsTab() {
    final padH = AdminBreakpoints.pagePadH(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(padH, 8, padH, 28),
      children: [
        LayoutBuilder(
          builder: (context, kpiConstraints) {
            final w = kpiConstraints.maxWidth;
            final cols = (w < 960 ? 2 : 3);
            final isPhone = w < AdminBreakpoints.phone;
            final kpis = <Widget>[
              StatKpiCard(
                title: tx('شۆفێرانی ئۆنلاین'),
                value: '${_kpis['online_drivers'] ?? 0} / ${_kpis['total_drivers'] ?? 0}',
                subtitle: tx('${_kpis['verified_drivers'] ?? 0} پشتڕاستکراو'),
                icon: Icons.two_wheeler_rounded,
                accentColor: RegaColors.emeraldDark,
              ),
              StatKpiCard(
                title: tx('بەڵگەنامەی چاوەڕوانکراو (KYC)'),
                value: '${_kpis['pending_kyc_docs'] ?? 0}',
                subtitle: tx('پشکنینی پێویستە'),
                icon: Icons.fact_check_rounded,
                accentColor: RegaColors.orange,
              ),
              StatKpiCard(
                title: tx('گەیاندنە تەواوکراوەکان'),
                value: '${_kpis['completed_deliveries'] ?? 0}',
                subtitle: tx('لە ڕێگادا: ${_kpis['in_transit_orders'] ?? 0}'),
                icon: Icons.check_circle_rounded,
                accentColor: RegaColors.blue,
              ),
              StatKpiCard(
                title: tx('کۆی کرێ و داهاتی شۆفێران'),
                value: formatIqd(_kpis['total_driver_earnings'] as num?, lang: widget.lang),
                subtitle: tx('پاداشت: ${formatIqd(_kpis['total_waiting_bonus'] as num?, lang: widget.lang)}'),
                icon: Icons.savings_rounded,
                accentColor: RegaColors.purple,
              ),
              StatKpiCard(
                title: tx('پارەی کاشی لای شۆفێران (COD)'),
                value: formatIqd(_kpis['total_cod_cash_held'] as num?, lang: widget.lang),
                subtitle: tx('ئامادە بۆ وەرگرتنەوە'),
                icon: Icons.payments_rounded,
                accentColor: RegaColors.crimson,
              ),
              StatKpiCard(
                title: tx('کۆی پاکتاوی شۆفێران'),
                value: formatIqd(_kpis['driver_settlements_paid'] as num?, lang: widget.lang),
                subtitle: tx('یەکلاکراوە'),
                icon: Icons.verified_rounded,
                accentColor: RegaColors.goldDark,
              ),
            ];
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: kpis.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: isPhone ? 8 : 14,
                crossAxisSpacing: isPhone ? 8 : 14,
                mainAxisExtent: isPhone ? 80 : 162,
              ),
              itemBuilder: (_, idx) => kpis[idx],
            );
          },
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, cardConstraints) {
            final isPhone = cardConstraints.maxWidth < AdminBreakpoints.phone;
            final compact = cardConstraints.maxWidth < 720;
            return Card(
              child: Padding(
                padding: EdgeInsets.all(isPhone ? 14 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx('باڵانسی کاشی کۆکراوە (COD) و جزدان بۆ هەر شۆفێرێک'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 14),
                    ..._drivers.map((raw) {
                      final dp = raw as Map<String, dynamic>;
                      final u = dp['user'] as Map<String, dynamic>?;
                      final isOnline = dp['is_online'] == true;
                      final avatar = CircleAvatar(
                        backgroundColor: isOnline
                            ? RegaColors.emerald.withValues(alpha: 0.2)
                            : RC.bg(Colors.grey).withValues(alpha: 0.2),
                        child: Icon(
                          Icons.two_wheeler_rounded,
                          color: isOnline ? RegaColors.emeraldDark : RC.bg(Colors.grey),
                        ),
                      );
                      final titleText = tx('${u?['name'] ?? ''} (${dp['driver_code'] ?? ''})  •  ${u?['phone'] ?? ''}');
                      final subtitleText = tx('${dp['motor_type'] ?? ''} (${dp['plate_number'] ?? ''})  •  ${dp['total_deliveries'] ?? 0} گەیاندن  •  جزدان: ${formatIqd(dp['wallet_balance'] as num?, lang: widget.lang)}');
                      final codText = tx('کاشی COD: ${formatIqd(dp['cash_collected_hand'] as num?, lang: widget.lang)}');

                      if (compact) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: RC.bg(Colors.grey).withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  avatar,
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          titleText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          subtitleText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12, color: RC.fg(Colors.grey.shade600)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    codText,
                                    style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.crimson),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _showSettleDriverCodDialog(dp),
                                    child: Text(tx('پاکتاوی COD')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                        leading: avatar,
                        title: Text(
                          titleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          subtitleText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  codText,
                                  style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.crimson),
                                ),
                              ],
                            ),
                            ElevatedButton(
                              onPressed: () => _showSettleDriverCodDialog(dp),
                              child: Text(tx('پاکتاوی COD')),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

