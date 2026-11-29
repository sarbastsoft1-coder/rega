import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../map/rega_standard_map.dart';
import '../rega_i18n.dart';

class AdminLiveRadarDialog extends StatefulWidget {
  final ApiClient api;

  const AdminLiveRadarDialog({super.key, required this.api});

  @override
  State<AdminLiveRadarDialog> createState() => _AdminLiveRadarDialogState();
}

class _AdminLiveRadarDialogState extends State<AdminLiveRadarDialog> {
  final GlobalKey<RegaStandardMapState> _regaMapKey = GlobalKey();
  static const LatLng _radarCenter = LatLng(34.6295, 45.3159);
  Timer? _pollTimer;

  List<dynamic> _drivers = [];
  List<dynamic> _sessions = [];
  int _tickCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchRadar();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) => _fetchRadar());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchRadar() async {
    try {
      final data = await widget.api.getLiveRadar();
      if (!mounted) return;
      setState(() {
        _tickCount += 1;
        _drivers = data['drivers'] as List<dynamic>? ?? [];
        _sessions = data['live_sessions'] as List<dynamic>? ?? [];
      });
    } catch (_) {}
  }

  List<Map<String, dynamic>> _sortedDrivers() {
    final list = _drivers.map((e) => Map<String, dynamic>.from(e as Map)).toList();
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
    for (final raw in _sessions) {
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

  Widget _presenceChip(bool online, AdminSurfaces surfaces) {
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
        tx(online ? AppStrings.tr('active', 'ku') : AppStrings.tr('inactive', 'ku')),
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }

  Future<void> _focusDriverOnMap(Map<String, dynamic> dm) async {
    final lat = (dm['current_lat'] as num?)?.toDouble() ?? (dm['lat'] as num?)?.toDouble();
    final lng = (dm['current_lng'] as num?)?.toDouble() ?? (dm['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    await _regaMapKey.currentState?.moveTo(LatLng(lat, lng), zoom: 16.2);
  }

  Future<void> _fitMapToMarkers() async {
    final points = <LatLng>[];
    for (final raw in _sessions) {
      final s = raw as Map<String, dynamic>;
      for (final key in ['store_lat', 'customer_lat', 'driver_lat']) {
        final lat = (s[key] as num?)?.toDouble();
        final lngKey = key.replaceAll('lat', 'lng');
        final lng = (s[lngKey] as num?)?.toDouble();
        if (lat != null && lng != null) points.add(LatLng(lat, lng));
      }
    }
    for (final raw in _drivers) {
      final d = raw as Map<String, dynamic>;
      if (d['is_online'] != true) continue;
      final lat = (d['current_lat'] as num?)?.toDouble() ?? (d['lat'] as num?)?.toDouble();
      final lng = (d['current_lng'] as num?)?.toDouble() ?? (d['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) points.add(LatLng(lat, lng));
    }
    if (points.isEmpty) {
      await _regaMapKey.currentState?.moveTo(_radarCenter, zoom: 14.5);
      return;
    }
    await _regaMapKey.currentState?.fitPoints(points);
  }

  Marker _buildPin({
    required LatLng point,
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Marker(
      point: point,
      width: 112,
      height: 70,
      alignment: Alignment.bottomCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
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
            child: Icon(icon, color: Colors.white, size: 18),
          ),
        ],
      ),
    );
  }

  (List<Polyline>, List<Marker>) _buildRadarLayers() {
    final polylines = <Polyline>[];
    final markers = <Marker>[];

    for (final raw in _sessions) {
      final s = raw as Map<String, dynamic>;
      final store = (s['store'] as Map<String, dynamic>?) ?? const {};
      final cust = (s['customer'] as Map<String, dynamic>?) ?? const {};
      final drv = (s['driver'] as Map<String, dynamic>?) ?? const {};

      final sPt = LatLng(
        (store['lat'] as num?)?.toDouble() ??
            (s['store_lat'] as num?)?.toDouble() ??
            34.6295,
        (store['lng'] as num?)?.toDouble() ??
            (s['store_lng'] as num?)?.toDouble() ??
            45.3159,
      );
      final cPt = LatLng(
        (cust['lat'] as num?)?.toDouble() ??
            (s['customer_lat'] as num?)?.toDouble() ??
            34.6345,
        (cust['lng'] as num?)?.toDouble() ??
            (s['customer_lng'] as num?)?.toDouble() ??
            45.3220,
      );
      final dPt = LatLng(
        (drv['lat'] as num?)?.toDouble() ??
            (s['driver_lat'] as num?)?.toDouble() ??
            34.6315,
        (drv['lng'] as num?)?.toDouble() ??
            (s['driver_lng'] as num?)?.toDouble() ??
            45.3185,
      );
      final etaSecs = (s['eta_seconds'] as num?)?.toInt() ?? 0;
      final ref = (s['order_ref'] ?? '').toString();

      polylines.add(
        Polyline(
          points: [sPt, dPt, cPt],
          color: const Color(0xFF16A34A),
          strokeWidth: 4.5,
          borderColor: const Color(0xFF064E3B),
          borderStrokeWidth: 1.5,
        ),
      );

      markers.add(
        _buildPin(
          point: sPt,
          icon: Icons.storefront_rounded,
          color: const Color(0xFFEA580C),
          label: (store['name'] ?? s['store_name'] ?? 'فرۆشگا').toString(),
        ),
      );
      markers.add(
        _buildPin(
          point: cPt,
          icon: Icons.home_rounded,
          color: const Color(0xFF0284C7),
          label: (cust['name'] ?? s['customer_name'] ?? 'کڕیار').toString(),
        ),
      );
      markers.add(
        _buildPin(
          point: dPt,
          icon: Icons.two_wheeler_rounded,
          color: const Color(0xFF16A34A),
          label: '#$ref • ${etaSecs}s',
        ),
      );
    }

    for (final raw in _drivers) {
      final d = raw as Map<String, dynamic>;
      if (d['is_online'] != true) continue;
      final lat = (d['current_lat'] as num?)?.toDouble() ??
          (d['lat'] as num?)?.toDouble();
      final lng = (d['current_lng'] as num?)?.toDouble() ??
          (d['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      final user = (d['user'] as Map<String, dynamic>?) ?? const {};
      final label =
          (user['name'] ?? d['name'] ?? d['driver_code'] ?? 'کاپتن').toString();

      markers.add(
        _buildPin(
          point: LatLng(lat, lng),
          icon: Icons.two_wheeler_rounded,
          color: const Color(0xFF00B34B),
          label: label,
        ),
      );
    }

    return (polylines, markers);
  }

  Widget _toolbarChip(
    BuildContext context, {
    required String label,
    IconData? icon,
    VoidCallback? onTap,
  }) {
    final surfaces = AdminSurfaces.of(context);
    return Material(
      color: surfaces.elevated.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: surfaces.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: surfaces.textSecondary),
                const SizedBox(width: 6),
              ],
              Text(
                tx(label),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: surfaces.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDriverTile(Map<String, dynamic> dm, AdminSurfaces surfaces) {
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
                  _presenceChip(online, surfaces),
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

  Widget _buildDriversPanel({
    required AdminSurfaces surfaces,
    ScrollController? scrollController,
    bool showHandle = false,
  }) {
    final drivers = _sortedDrivers();
    final onlineCount = drivers.where((d) => d['is_online'] == true).length;

    return Container(
      decoration: surfaces.cardDecoration(radius: showHandle ? 20 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHandle)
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
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tx(isPhoneContext() ? 'ڕاداری زیندووی کەلار' : 'شۆفێرانی زیندوو'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: surfaces.textPrimary,
                    ),
                  ),
                ),
                Text(
                  tx('$onlineCount • ${_sessions.length} گەشت • #$_tickCount'),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: surfaces.textTertiary),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: surfaces.hairline),
          Expanded(
            child: drivers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        tx('هیچ شۆفێرێک لە ڕاداردا نییە'),
                        style: TextStyle(color: surfaces.textSecondary),
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: 10),
                    itemCount: drivers.length,
                    separatorBuilder: (context, index) =>
                        Divider(height: 1, color: surfaces.hairline),
                    itemBuilder: (context, i) =>
                        _buildDriverTile(drivers[i], surfaces),
                  ),
          ),
        ],
      ),
    );
  }

  bool isPhoneContext() {
    return MediaQuery.sizeOf(context).width < AdminBreakpoints.phone;
  }

  Widget _buildMapStack({
    required List<Polyline> polylines,
    required List<Marker> markers,
    required bool isPhone,
    required bool showPanelBeside,
  }) {
    final surfaces = AdminSurfaces.of(context);
    final onlineCount = _sortedDrivers().where((d) => d['is_online'] == true).length;

    return Stack(
      fit: StackFit.expand,
      children: [
        RegaStandardMap(
          key: _regaMapKey,
          center: _radarCenter,
          zoom: isPhone ? 13.8 : 14.5,
          showCustomerControls: true,
          topControlsOffset: isPhone ? 62 : 54,
          bottomControlsOffset: showPanelBeside ? 18 : 22,
          polylines: polylines,
          markers: markers,
        ),
        Positioned(
          top: isPhone ? 8 : 10,
          left: isPhone ? 8 : 10,
          right: isPhone ? 8 : 10,
          child: Row(
            children: [
              if (!showPanelBeside)
                Expanded(
                  child: Text(
                    tx('ڕاداری زیندووی کەلار'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: isPhone ? 13 : 14,
                      color: surfaces.textPrimary,
                      shadows: const [
                        Shadow(color: Colors.white, blurRadius: 8),
                        Shadow(color: Colors.white, blurRadius: 14),
                      ],
                    ),
                  ),
                )
              else
                const Spacer(),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  _toolbarChip(
                    context,
                    label: 'LIVE • $onlineCount',
                    onTap: null,
                  ),
                  _toolbarChip(
                    context,
                    label: 'نوێکردنەوە',
                    icon: Icons.refresh_rounded,
                    onTap: _fetchRadar,
                  ),
                  _toolbarChip(
                    context,
                    label: 'گونجاندن',
                    icon: Icons.crop_free_rounded,
                    onTap: _fitMapToMarkers,
                  ),
                  _toolbarChip(
                    context,
                    label: 'داخستن',
                    icon: Icons.close_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = AdminSurfaces.of(context);
    final screenW = MediaQuery.sizeOf(context).width;
    final screenH = MediaQuery.sizeOf(context).height;
    final isPhone = screenW < AdminBreakpoints.phone;
    final hasSidePanel = screenW >= AdminBreakpoints.phone;
    final dialogW =
        isPhone ? screenW - 16 : AdminBreakpoints.dialogWidth(context, max: 1120);
    final dialogH = isPhone
        ? screenH * 0.96
        : AdminBreakpoints.dialogMaxHeight(context, fraction: 0.90);
    final (polylines, markers) = _buildRadarLayers();

    final mapArea = _buildMapStack(
      polylines: polylines,
      markers: markers,
      isPhone: isPhone,
      showPanelBeside: hasSidePanel,
    );

    Widget body;
    if (hasSidePanel) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: mapArea),
          SizedBox(
            width: math.min(360.0, screenW * 0.32),
            child: _buildDriversPanel(surfaces: surfaces),
          ),
        ],
      );
    } else {
      body = Stack(
        children: [
          Positioned.fill(child: mapArea),
          DraggableScrollableSheet(
            initialChildSize: 0.28,
            minChildSize: 0.22,
            maxChildSize: 0.82,
            builder: (ctx, scrollController) {
              return _buildDriversPanel(
                surfaces: surfaces,
                scrollController: scrollController,
                showHandle: true,
              );
            },
          ),
        ],
      );
    }

    return Dialog(
      insetPadding: isPhone
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 10)
          : AdminBreakpoints.dialogInset(context),
      backgroundColor: surfaces.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isPhone ? 16 : 22),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: body,
      ),
    );
  }
}