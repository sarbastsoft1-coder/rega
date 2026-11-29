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
import '../widgets/admin_top_header.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
import '../widgets/common_widgets.dart';
/// Representation of a dashboard recent order
class RecentOrderEntry {
  final String orderCode;
  final String customerName;
  final String storeName;
  final String courierName;
  final String courierAvatar;
  final String status;
  final String time;
  final String amount;
  final String date;

  RecentOrderEntry({
    required this.orderCode,
    required this.customerName,
    required this.storeName,
    required this.courierName,
    required this.courierAvatar,
    required this.status,
    required this.time,
    required this.amount,
    required this.date,
  });
}

class DashboardScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({
    super.key,
    required this.api,
    required this.lang,
    required this.onNavigateTab,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _topSearchCtrl = TextEditingController();
  final GlobalKey<RegaStandardMapState> _regaMapKey = GlobalKey();
  Timer? _refreshTimer;
  bool _isLoading = true;

  String _selectedDays = 'days_7';
  String _selectedOrderFilter = 'filter_all';

  // Live KPI Metrics from existing dashboard API
  String _totalOrders = '٠';
  String _totalCustomers = '٠';
  String _totalVendors = '٠';
  String _totalDrivers = '٠';
  String _totalRevenue = '٠';

  List<({String date, double completed, double pending, double onTheWay})> _chartData = [];

  List<LatLng> _courierPositions = [];
  final LatLng _centerLocus = const LatLng(34.6295, 45.3159);

  List<RecentOrderEntry> _recentOrders = [];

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

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _loadDashboardData(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _topSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncDashboardMapMarkers() async {}

  List<CircleMarker> _buildDashboardCircles() {
    return [
      CircleMarker(
        point: _centerLocus,
        radius: 38,
        color: const Color(0xFFFF5722).withValues(alpha: 0.14),
        borderColor: const Color(0xFFFF5722),
        borderStrokeWidth: 1.8,
      ),
    ];
  }

  List<Marker> _buildDashboardMarkers() {
    return [
      Marker(
        point: _centerLocus,
        width: 84,
        height: 36,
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
      ..._courierPositions.map(
        (pos) => Marker(
          point: pos,
          width: 36,
          height: 36,
          alignment: Alignment.center,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.2),
            ),
            child: const Icon(
              Icons.two_wheeler_rounded,
              color: Colors.white,
              size: 17,
            ),
          ),
        ),
      ),
    ];
  }

  Future<void> _loadDashboardData({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    try {
      final days = _selectedDays == 'days_14'
          ? 14
          : (_selectedDays == 'days_30' ? 30 : 7);
      final res = await widget.api.getDashboard(days: days);
      final data = res['data'] as Map<String, dynamic>? ?? res;
      final kpis = data['kpis'] as Map<String, dynamic>? ?? {};

      final totalOrdersCount = (kpis['total_orders'] as num?)?.toInt() ?? 0;
      final totalCustomersCount = (kpis['total_customers'] as num?)?.toInt() ?? 0;
      final totalStoresCount =
          (kpis['total_stores'] as num?)?.toInt() ?? (kpis['online_stores'] as num?)?.toInt() ?? 0;
      final totalDriversCount =
          (kpis['total_drivers'] as num?)?.toInt() ?? (kpis['online_drivers'] as num?)?.toInt() ?? 0;
      final totalGmv = (kpis['total_gmv'] as num?)?.toDouble() ?? 0.0;

      final revChart = data['revenue_chart'] as List<dynamic>? ?? [];
      final List<({String date, double completed, double pending, double onTheWay})> mappedChart = [];
      if (revChart.isNotEmpty) {
        for (final item in revChart) {
          final m = item as Map<String, dynamic>;
          final label = _toDigits(m['label']?.toString() ?? '');
          final completed = (m['delivered_count'] as num?)?.toDouble() ?? 0.0;
          final pending = (m['pending_count'] as num?)?.toDouble() ??
              (m['active_count'] as num?)?.toDouble() ??
              0.0;
          final onTheWay = (m['on_the_way_count'] as num?)?.toDouble() ?? 0.0;
          mappedChart.add((date: label, completed: completed, pending: pending, onTheWay: onTheWay));
        }
      }

      final rawOrders = data['recent_orders'] as List<dynamic>? ?? [];
      final List<RecentOrderEntry> mappedOrders = [];
      for (final ro in rawOrders) {
        final m = ro as Map<String, dynamic>;
        final cust = m['customer'] as Map<String, dynamic>? ?? {};
        final store = m['store'] as Map<String, dynamic>? ?? {};
        final driver = m['driver'] as Map<String, dynamic>? ?? {};
        final orderNum = m['order_number']?.toString() ?? '#RA-${m['id']}';
        final custName = cust['name']?.toString() ??
            m['customer_name']?.toString() ??
            AppStrings.tr('customer_fallback', widget.lang);
        final storeName = store['name_ku']?.toString() ??
            store['name_en']?.toString() ??
            AppStrings.tr('store_fallback', widget.lang);
        final driverName =
            driver['name']?.toString() ?? AppStrings.tr('waiting_driver', widget.lang);
        final st = m['status']?.toString() ?? 'pending';
        final createdAt = m['created_at']?.toString() ?? '';
        String timeStr = '—';
        String dateStr = '—';
        if (createdAt.isNotEmpty) {
          try {
            final dt = DateTime.parse(createdAt).toLocal();
            timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
            dateStr =
                '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
          } catch (_) {}
        }
        final amountRaw = (m['total_amount'] as num?)?.toDouble() ?? 0.0;

        mappedOrders.add(
          RecentOrderEntry(
            orderCode: orderNum,
            customerName: custName,
            storeName: storeName,
            courierName: driverName,
            courierAvatar: '',
            status: st,
            time: _toDigits(timeStr),
            amount: formatIqd(amountRaw, lang: widget.lang),
            date: _toDigits(dateStr),
          ),
        );
      }

      final rawRadarDrivers = data['radar_drivers'] as List<dynamic>? ??
          (data['fleet_radar'] as Map?)?['drivers'] as List<dynamic>? ??
          [];
      final List<LatLng> mappedPositions = [];
      for (final rd in rawRadarDrivers) {
        final m = rd as Map<String, dynamic>;
        final lat = (m['lat'] as num?)?.toDouble();
        final lng = (m['lng'] as num?)?.toDouble();
        if (lat != null && lng != null && lat != 0.0) {
          mappedPositions.add(LatLng(lat, lng));
        }
      }

      if (!mounted) return;
      setState(() {
        _totalOrders = _toDigits(formatNumber(totalOrdersCount));
        _totalCustomers = _toDigits(formatNumber(totalCustomersCount));
        _totalVendors = _toDigits(formatNumber(totalStoresCount));
        _totalDrivers = _toDigits(formatNumber(totalDriversCount));
        _totalRevenue = formatIqd(totalGmv, lang: widget.lang);
        if (mappedChart.isNotEmpty) _chartData = mappedChart;
        if (mappedOrders.isNotEmpty) _recentOrders = mappedOrders;
        if (mappedPositions.isNotEmpty) _courierPositions = mappedPositions;
        _isLoading = false;
      });
      _syncDashboardMapMarkers();
    } catch (e) {
      if (!mounted) return;
      if (!silent) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padH = AdminBreakpoints.pagePadH(context);

    return Directionality(
      textDirection: widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopHeader(),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: Color(0xFF113E2E),
                    backgroundColor: Colors.transparent,
                  ),
                ),
              const SizedBox(height: 18),
              _buildKPICardsRow(),
              const SizedBox(height: 18),
              _buildMiddleCardsRow(),
              const SizedBox(height: 18),
              _buildLatestOrdersCard(),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // A. TOP HEADER
  // ============================================================================
  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 820;
        final phone = constraints.maxWidth < AdminBreakpoints.phone;

        final title = Text(
          AppStrings.tr('dashboard_title', widget.lang),
          style: TextStyle(
            fontSize: phone ? 18 : 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _topSearchCtrl,
          hintText: AppStrings.tr('dashboard_search_hint', widget.lang),
          onSearchChanged: (_) => setState(() {}),
          onGoToOrders: () => widget.onNavigateTab(1),
          onGoToStores: () => widget.onNavigateTab(6),
          onGoToDrivers: () => widget.onNavigateTab(3),
          onGoToSettings: () => widget.onNavigateTab(10),
        );

        if (constraints.maxWidth < AdminBreakpoints.headerCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: AlignmentDirectional.centerEnd, child: topActions),
              const SizedBox(height: 12),
              title,
            ],
          );
        } else if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: 12),
              Align(alignment: AlignmentDirectional.centerEnd, child: topActions),
            ],
          );
        } else {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: title),
              const SizedBox(width: 12),
              Flexible(child: topActions),
            ],
          );
        }
      },
    );
  }

  // ============================================================================
  // B. STATISTICS
  // ============================================================================
  Widget _buildKPICardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = adminKpiGap(width);
        final int cols = adminKpiCols(width);
        final double cardWidth = AdminBreakpoints.cardWidth(width, cols, gap);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: cardWidth,
              child: _buildStatCard(
                title: AppStrings.tr('dash_stat_orders', widget.lang),
                value: _totalOrders,
                icon: Icons.receipt_long_rounded,
                iconBg: RC.bg(const Color(0xFFDCFCE7)),
                iconColor: RC.fg(const Color(0xFF16A34A)),
                onTap: () => widget.onNavigateTab(2),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildStatCard(
                title: AppStrings.tr('dash_stat_customers', widget.lang),
                value: _totalCustomers,
                icon: Icons.groups_rounded,
                iconBg: RC.bg(const Color(0xFFE0F2FE)),
                iconColor: RC.fg(const Color(0xFF0284C7)),
                onTap: () => widget.onNavigateTab(4),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildStatCard(
                title: AppStrings.tr('dash_stat_vendors', widget.lang),
                value: _totalVendors,
                icon: Icons.storefront_rounded,
                iconBg: RC.bg(const Color(0xFFF3E8FF)),
                iconColor: RC.fg(const Color(0xFF9333EA)),
                onTap: () => widget.onNavigateTab(6),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildStatCard(
                title: AppStrings.tr('dash_stat_drivers', widget.lang),
                value: _totalDrivers,
                icon: Icons.delivery_dining_rounded,
                iconBg: RC.bg(const Color(0xFFFFF7ED)),
                iconColor: RC.fg(const Color(0xFFEA580C)),
                onTap: () => widget.onNavigateTab(3),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildStatCard(
                title: AppStrings.tr('dash_stat_revenue', widget.lang),
                value: _totalRevenue,
                icon: Icons.payments_rounded,
                iconBg: RC.bg(const Color(0xFFFEF3C7)),
                iconColor: RC.fg(const Color(0xFFD97706)),
                onTap: () => widget.onNavigateTab(8),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    String? trend,
    VoidCallback? onTap,
  }) {
    return AdminKpiTile(
      title: title,
      value: value,
      icon: icon,
      iconBg: iconBg,
      iconColor: iconColor,
      trend: trend,
      onTap: onTap,
    );
  }



  // ============================================================================
  // D. ANALYTICS (chart + map from existing data)
  // ============================================================================
  Widget _buildMiddleCardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AdminBreakpoints.chartsSideBySide;
        final phone = constraints.maxWidth < AdminBreakpoints.phone;
        final chartH = phone ? 280.0 : (constraints.maxWidth < AdminBreakpoints.tablet ? 320.0 : 340.0);

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: SizedBox(height: chartH, child: _buildChartCard())),
              const SizedBox(width: 14),
              Expanded(child: SizedBox(height: chartH, child: _buildMapCard())),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: phone ? 260.0 : chartH, child: _buildMapCard()),
            const SizedBox(height: 14),
            SizedBox(height: chartH, child: _buildChartCard()),
          ],
        );
      },
    );
  }

  Widget _buildMapCard() {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaces.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Text(
              AppStrings.tr('dashboard_delivery_map', widget.lang),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: surfaces.textPrimary,
              ),
            ),
          ),
          Divider(height: 1, color: surfaces.hairline),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              child: RegaStandardMap(
                key: _regaMapKey,
                center: _centerLocus,
                zoom: 14.2,
                showCustomerControls: true,
                circles: _buildDashboardCircles(),
                markers: _buildDashboardMarkers(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard() {
    final surfaces = AdminSurfaces.of(context);
    final days7 = AppStrings.tr('days_7', widget.lang);
    final days14 = AppStrings.tr('days_14', widget.lang);
    final days30 = AppStrings.tr('days_30', widget.lang);
    final dayKey = (_selectedDays == 'days_14' || _selectedDays == days14)
        ? 'days_14'
        : (_selectedDays == 'days_30' || _selectedDays == days30)
            ? 'days_30'
            : 'days_7';
    final dayValue = AppStrings.tr(dayKey, widget.lang);
    double maxScale = 400.0;
    for (final d in _chartData) {
      final tot = d.completed + d.pending + d.onTheWay;
      if (tot > maxScale) maxScale = tot;
    }
    maxScale = ((maxScale / 100).ceil() * 100).toDouble();
    if (maxScale < 400.0) maxScale = 400.0;

    return LayoutBuilder(
      builder: (context, cardC) {
        final narrow = cardC.maxWidth < 460 ||
            MediaQuery.sizeOf(context).width < AdminBreakpoints.phone;
        return Container(
          decoration: BoxDecoration(
            color: surfaces.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: surfaces.border),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 12 : 18,
            vertical: 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Text(
                        AppStrings.tr('dashboard_order_activity', widget.lang),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: surfaces.textPrimary,
                        ),
                      ),
                      _buildLegendDot(const Color(0xFF166534), AppStrings.tr('chart_legend_delivered', widget.lang)),
                      _buildLegendDot(const Color(0xFFEA580C), AppStrings.tr('chart_legend_pending', widget.lang)),
                      _buildLegendDot(const Color(0xFFCBD5E1), AppStrings.tr('chart_legend_on_the_way', widget.lang)),
                    ],
                  ),
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: surfaces.border),
                      color: surfaces.mutedFill,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: dayValue,
                        isDense: true,
                        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: surfaces.textSecondary),
                        dropdownColor: surfaces.card,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
                        items: [
                          DropdownMenuItem(value: days7, child: Text(tx(days7))),
                          DropdownMenuItem(value: days14, child: Text(tx(days14))),
                          DropdownMenuItem(value: days30, child: Text(tx(days30))),
                        ],
                        onChanged: (v) {
                          if (v == days14) {
                            setState(() => _selectedDays = 'days_14');
                          } else if (v == days30) {
                            setState(() => _selectedDays = 'days_30');
                          } else {
                            setState(() => _selectedDays = 'days_7');
                          }
                          _loadDashboardData();
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 22),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(tx('${maxScale.round()}'), style: TextStyle(fontSize: 10, color: surfaces.textTertiary, fontWeight: FontWeight.w600)),
                          Text(tx('${(maxScale * 0.75).round()}'), style: TextStyle(fontSize: 10, color: surfaces.textTertiary, fontWeight: FontWeight.w600)),
                          Text(tx('${(maxScale * 0.5).round()}'), style: TextStyle(fontSize: 10, color: surfaces.textTertiary, fontWeight: FontWeight.w600)),
                          Text(tx('${(maxScale * 0.25).round()}'), style: TextStyle(fontSize: 10, color: surfaces.textTertiary, fontWeight: FontWeight.w600)),
                          Text(tx('0'), style: TextStyle(fontSize: 10, color: surfaces.textTertiary, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, chartC) {
                          final availH = math.max(40.0, chartC.maxHeight - 28.0);
                          final minSlotW = narrow ? 36.0 : 48.0;
                          final needsScroll = _chartData.length * minSlotW > chartC.maxWidth;

                          return Stack(
                            children: [
                              Positioned.fill(
                                bottom: 22,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: List.generate(
                                    5,
                                    (index) => Container(
                                      height: 1,
                                      color: surfaces.hairline,
                                    ),
                                  ),
                                ),
                              ),
                              if (_chartData.isEmpty)
                                Positioned.fill(
                                  child: Center(
                                    child: Text(
                                      tx(AppStrings.tr('refresh', widget.lang)),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: surfaces.textTertiary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                )
                              else if (needsScroll)
                                Positioned.fill(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: SizedBox(
                                      width: _chartData.length * minSlotW,
                                      height: chartC.maxHeight,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: _chartData
                                            .map((d) => SizedBox(
                                                  width: minSlotW,
                                                  child: _buildStackedBarColumn(
                                                    d,
                                                    availH: availH,
                                                    maxScale: maxScale,
                                                    narrow: narrow,
                                                  ),
                                                ))
                                            .toList(),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Positioned.fill(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: _chartData
                                        .map((d) => Expanded(
                                              child: _buildStackedBarColumn(
                                                d,
                                                availH: availH,
                                                maxScale: maxScale,
                                                narrow: narrow,
                                              ),
                                            ))
                                        .toList(),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    final surfaces = AdminSurfaces.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          tx(label),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
        ),
      ],
    );
  }

  Widget _buildStackedBarColumn(
    ({String date, double completed, double pending, double onTheWay}) d, {
    required double availH,
    required double maxScale,
    required bool narrow,
  }) {
    final barW = narrow ? 18.0 : 24.0;
    final hCompleted = (d.completed / maxScale) * availH;
    final hPending = (d.pending / maxScale) * availH;
    final hOnTheWay = (d.onTheWay / maxScale) * availH;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: barW,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(5)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(height: hOnTheWay, color: const Color(0xFFCBD5E1)),
              Container(height: hPending, color: const Color(0xFFEA580C)),
              Container(height: hCompleted, color: const Color(0xFF166534)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          tx(d.date),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: narrow ? 9 : 10,
            fontWeight: FontWeight.w600,
            color: AdminSurfaces.of(context).textSecondary,
          ),
        ),
      ],
    );
  }

  // ============================================================================
  // C. ORDERS OVERVIEW
  // ============================================================================
  Widget _buildLatestOrdersCard() {
    final surfaces = AdminSurfaces.of(context);
    TextStyle headerStyle() => TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 12,
          color: surfaces.textSecondary,
        );
    return Container(
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaces.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < AdminBreakpoints.phone ? 12 : 16,
              vertical: 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.tr('dashboard_recent_orders', widget.lang),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: surfaces.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterPill('filter_all'),
                      const SizedBox(width: 6),
                      _buildFilterPill('col_vendor'),
                      const SizedBox(width: 6),
                      _buildFilterPill('col_customer'),
                      const SizedBox(width: 6),
                      _buildFilterPill('col_courier'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: surfaces.hairline),
          LayoutBuilder(
            builder: (context, constraints) {
              if (_recentOrders.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Text(
                      tx(AppStrings.tr('no_results', widget.lang)),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: surfaces.textTertiary,
                      ),
                    ),
                  ),
                );
              }

              if (constraints.maxWidth < AdminBreakpoints.phone) {
                return Column(
                  children: _recentOrders.map(_buildOrderMobileCard).toList(),
                );
              }

              final tableWidth = constraints.maxWidth > 780 ? constraints.maxWidth : 780.0;
              return Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_order', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                              const SizedBox(width: 6),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_customer', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                              const SizedBox(width: 6),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_vendor', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                              const SizedBox(width: 6),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_amount', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                              const SizedBox(width: 6),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_status', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                              const SizedBox(width: 6),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_date', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: headerStyle())),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: surfaces.hairline),
                        ..._recentOrders.map((o) => _buildOrderRow(o)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPill(String key) {
    final surfaces = AdminSurfaces.of(context);
    final active = _selectedOrderFilter == key;
    return InkWell(
      onTap: () => setState(() => _selectedOrderFilter = key),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF113E2E) : surfaces.chipFill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? const Color(0xFF113E2E) : surfaces.border),
        ),
        child: Text(
          AppStrings.tr(key, widget.lang),
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? Colors.white : surfaces.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildOrderMobileCard(RecentOrderEntry o) {
    final surfaces = AdminSurfaces.of(context);
    return InkWell(
      onTap: () => widget.onNavigateTab(1),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: surfaces.hairline)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tx(o.orderCode),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: surfaces.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: _statusBg(o.status),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tx(_statusLabel(o.status)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusFg(o.status),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tx(o.customerName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: surfaces.textPrimary),
            ),
            const SizedBox(height: 2),
            Text(
              tx(o.storeName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tx(o.amount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textPrimary),
                  ),
                ),
                Text(
                  tx(o.date),
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderRow(RecentOrderEntry o) {
    final surfaces = AdminSurfaces.of(context);
    return InkWell(
      onTap: () => widget.onNavigateTab(1),
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: surfaces.hairline)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                tx(o.orderCode),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: surfaces.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: Text(
                tx(o.customerName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: surfaces.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: Text(
                tx(o.storeName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: surfaces.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: Text(
                tx(o.amount),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: surfaces.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: _statusBg(o.status),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tx(_statusLabel(o.status)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _statusFg(o.status),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: Text(
                tx('${o.date}  ${o.time}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: surfaces.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _statusFg(String status) {
    switch (status) {
      case 'delivered':
      case 'completed':
        return const Color(0xFF16A34A);
      case 'on_the_way':
      case 'arrived_customer':
      case 'picked_up':
        return const Color(0xFFEA580C);
      case 'preparing':
      case 'ready':
        return const Color(0xFF4338CA);
      case 'cancelled':
      case 'rejected':
        return const Color(0xFFDC2626);
      case 'pending':
      default:
        return const Color(0xFFD97706);
    }
  }

  String _statusLabel(String status) {
    if (status == 'completed') return AppStrings.statusLabel('delivered', widget.lang);
    return AppStrings.statusLabel(status, widget.lang);
  }

  Color _statusBg(String status) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case 'delivered':
      case 'completed':
        return dark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7);
      case 'on_the_way':
      case 'arrived_customer':
      case 'picked_up':
        return dark ? const Color(0xFF3B2112) : const Color(0xFFFFEDD5);
      case 'preparing':
      case 'ready':
        return dark ? const Color(0xFF1E1B4B) : const Color(0xFFE0E7FF);
      case 'cancelled':
      case 'rejected':
        return dark ? const Color(0xFF3F1D1D) : const Color(0xFFFEE2E2);
      case 'pending':
      default:
        return dark ? const Color(0xFF422006) : const Color(0xFFFEF3C7);
    }
  }
}
