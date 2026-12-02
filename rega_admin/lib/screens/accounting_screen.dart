import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/services/backup_download_io.dart'
    if (dart.library.html) '../core/services/backup_download_web.dart';
import '../core/services/shop_statement_print.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';

class AccountingScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const AccountingScreen({super.key, required this.api, required this.lang});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _period = 'month';
  bool _loading = true;
  String? _error;

  Map<String, dynamic> _dash = {};
  List<dynamic> _shops = [];
  List<dynamic> _orders = [];
  Map<String, dynamic> _settings = {};
  Map<String, dynamic> _report = {};
  List<dynamic> _transactions = [];

  final _commissionCtrl = TextEditingController();
  final _orderSearchCtrl = TextEditingController();
  final _shopSearchCtrl = TextEditingController();
  String _orderStatus = 'all';
  int? _selectedShopId;
  /// null = global default rate; otherwise selected vendor store id
  int? _settingsStoreId;
  List<dynamic> _settingsStores = [];

  bool _exportingCsv = false;
  bool _exportingPng = false;
  final GlobalKey _reportChartsKey = GlobalKey();

  String get _lang => widget.lang;

  String _t(String key) => AppStrings.tr(key, _lang);

  String _tp(String key, Map<String, String> params) => AppStrings.trParams(key, _lang, params);

  String _localizedStoreName(Map<String, dynamic> m) {
    final lang = _lang == 'ckb' ? 'ku' : _lang;
    final ku = m['name_ku']?.toString().trim() ?? '';
    final ar = m['name_ar']?.toString().trim() ?? '';
    final en = m['name_en']?.toString().trim() ?? '';
    if (lang == 'en') {
      return en.isNotEmpty ? en : (ku.isNotEmpty ? ku : (ar.isNotEmpty ? ar : _t('acc_shop_fallback')));
    }
    if (lang == 'ar') {
      return ar.isNotEmpty ? ar : (ku.isNotEmpty ? ku : (en.isNotEmpty ? en : _t('acc_shop_fallback')));
    }
    return ku.isNotEmpty ? ku : (en.isNotEmpty ? en : (ar.isNotEmpty ? ar : _t('acc_shop_fallback')));
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 6, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _commissionCtrl.dispose();
    _orderSearchCtrl.dispose();
    _shopSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dash = await widget.api.getAccountingDashboard(period: _period);
      final shopsRes = await widget.api.getAccountingShops(
        period: _period,
        q: _shopSearchCtrl.text.trim().isEmpty ? null : _shopSearchCtrl.text.trim(),
      );
      final ordersRes = await widget.api.getAccountingOrders(
        status: _orderStatus,
        orderId: _orderSearchCtrl.text.trim().isEmpty ? null : _orderSearchCtrl.text.trim(),
        storeId: _selectedShopId?.toString(),
      );
      final settings = await widget.api.getProfitSettings();
      final report = await widget.api.getAccountingReports(period: _period);
      final txRes = await widget.api.getAccountingTransactions();

      if (!mounted) return;
      final settingsStores = settings['stores'] as List<dynamic>? ?? [];
      final selectedRate = _rateForSettingsStore(
        settingsStores,
        _settingsStoreId,
        fallback: settings['default_commission_percentage'] ??
            settings['commission_percentage'] ??
            dash['commission_percentage'] ??
            20,
      );
      setState(() {
        _dash = dash;
        _shops = shopsRes['data'] as List<dynamic>? ?? [];
        _orders = ordersRes['data'] as List<dynamic>? ?? [];
        _settings = settings;
        _settingsStores = settingsStores;
        _commissionCtrl.text = '$selectedRate';
        _report = report;
        _transactions = txRes['data'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = AdminSurfaces.of(context);
    final periods = <(String, String)>[
      ('today', _t('acc_period_today')),
      ('week', _t('acc_period_week')),
      ('month', _t('acc_period_month')),
      ('year', _t('acc_period_year')),
    ];

    return Column(
      children: [
        Builder(
          builder: (context) {
            final padH = AdminBreakpoints.pagePadH(context);
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(padH, 14, padH, 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final phone = constraints.maxWidth < AdminBreakpoints.phone;
                      final title = Text(
                        _t('acc_title'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: phone ? 18 : 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: surfaces.textPrimary,
                        ),
                      );
                      final controls = Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final p in periods) _periodPill(p.$1, p.$2),
                          IconButton(
                            onPressed: _loading ? null : _loadAll,
                            icon: const Icon(Icons.refresh_rounded),
                            tooltip: _t('refresh'),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      );
                      if (constraints.maxWidth < AdminBreakpoints.headerInline) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            const SizedBox(height: 10),
                            controls,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: title),
                          const SizedBox(width: 12),
                          Flexible(child: controls),
                        ],
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
        Material(
          color: surfaces.elevated,
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: AdminBreakpoints.pagePadH(context).clamp(8, 24)),
            labelPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            indicatorColor: RegaColors.orange,
            indicatorWeight: 3,
            labelColor: RegaColors.orange,
            unselectedLabelColor: surfaces.textSecondary,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            dividerColor: surfaces.hairline,
            splashFactory: InkRipple.splashFactory,
            tabs: [
              Tab(text: _t('acc_tab_dashboard')),
              Tab(text: _t('acc_tab_shops')),
              Tab(text: _t('acc_tab_orders')),
              Tab(text: _t('acc_tab_settings')),
              Tab(text: _t('acc_tab_reports')),
              Tab(text: _t('acc_tab_transactions')),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(AdminBreakpoints.pagePadH(context)),
                        child: ErrorRetryView(message: _error!, onRetry: _loadAll),
                      ),
                    )
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildDashboard(),
                        _buildShops(),
                        _buildOrders(),
                        _buildSettings(),
                        _buildReports(),
                        _buildTransactions(),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildDashboard() {
    final surfaces = AdminSurfaces.of(context);
    final padH = AdminBreakpoints.pagePadH(context);
    final stats = Map<String, dynamic>.from(_dash['stats'] as Map? ?? {});
    final series = (_dash['series'] as List?) ?? [];
    final byShop = (_dash['profit_by_shop'] as List?) ?? [];
    final topProducts = (_dash['top_products'] as List?) ?? [];
    final defaultPct = '${_dash['commission_percentage'] ?? 20}';

    final kpiTiles = <Widget>[
      _accKpiTile(
        title: _t('acc_kpi_total_orders'),
        value: '${stats['total_orders'] ?? 0}',
        icon: Icons.receipt_long_rounded,
        iconBg: RC.bg(const Color(0xFFEFF6FF)),
        iconColor: RC.fg(const Color(0xFF2563EB)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_completed'),
        value: '${stats['completed_orders'] ?? 0}',
        icon: Icons.check_circle_outline,
        iconBg: RC.bg(const Color(0xFFDCFCE7)),
        iconColor: RC.fg(const Color(0xFF16A34A)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_cancelled'),
        value: '${stats['cancelled_orders'] ?? 0}',
        icon: Icons.cancel_outlined,
        iconBg: RC.bg(const Color(0xFFFEE2E2)),
        iconColor: RC.fg(const Color(0xFFDC2626)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_total_sales'),
        value: formatIqd(stats['total_sales_revenue'] as num?, lang: _lang),
        icon: Icons.payments_outlined,
        iconBg: RC.bg(const Color(0xFFFFEDD5)),
        iconColor: RC.fg(const Color(0xFFEA580C)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_total_costs'),
        value: formatIqd(stats['total_product_costs'] as num?, lang: _lang),
        icon: Icons.inventory_2_outlined,
        iconBg: RC.bg(const Color(0xFFF3E8FF)),
        iconColor: RC.fg(const Color(0xFF9333EA)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_gross_profit'),
        value: formatIqd(stats['total_gross_profit'] as num?, lang: _lang),
        icon: Icons.trending_up_rounded,
        iconBg: RC.bg(const Color(0xFFDCFCE7)),
        iconColor: RC.fg(RegaColors.emeraldDark),
      ),
      _accKpiTile(
        title: _t('acc_kpi_admin_profit'),
        value: formatIqd(stats['total_admin_profit'] as num?, lang: _lang),
        icon: Icons.account_balance_rounded,
        iconBg: RC.bg(const Color(0xFFECFDF5)),
        iconColor: RC.fg(RegaColors.forestGreen),
        trend: _tp('acc_default_rate', {'pct': defaultPct}),
      ),
      _accKpiTile(
        title: _t('acc_kpi_seller_profit'),
        value: formatIqd(stats['total_seller_profit'] as num?, lang: _lang),
        icon: Icons.storefront_outlined,
        iconBg: RC.bg(const Color(0xFFFFEDD5)),
        iconColor: RC.fg(RegaColors.goldDark),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactList = constraints.maxWidth < 600;
        final gap = adminKpiGap(constraints.maxWidth);
        final cols = adminKpiCols(constraints.maxWidth);
        final cardWidth = AdminBreakpoints.cardWidth(constraints.maxWidth, cols, gap);

        return ListView(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: 14),
          children: [
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tile in kpiTiles)
                  SizedBox(width: cardWidth, child: tile),
              ],
            ),
            const SizedBox(height: 20),
            Text(_t('acc_profit_by_shop'), style: _sectionTitleStyle()),
            const SizedBox(height: 8),
            if (byShop.isEmpty)
              Text(_t('acc_no_shops'), style: TextStyle(color: surfaces.textSecondary, fontWeight: FontWeight.w600))
            else if (compactList)
              ...byShop.take(10).map((s) => _dashboardShopCompactRow(Map<String, dynamic>.from(s as Map), surfaces))
            else
              _accPanelTable(
                rows: [
                  for (final s in byShop.take(10))
                    _dashboardShopPanelRow(Map<String, dynamic>.from(s as Map)),
                ],
              ),
            const SizedBox(height: 16),
            Text(_t('acc_top_products'), style: _sectionTitleStyle()),
            const SizedBox(height: 8),
            if (topProducts.isEmpty)
              Text(_t('acc_no_chart_data'), style: TextStyle(color: surfaces.textSecondary, fontWeight: FontWeight.w600))
            else if (compactList)
              ...topProducts.take(10).map((p) => _dashboardProductCompactRow(Map<String, dynamic>.from(p as Map), surfaces))
            else
              _accPanelTable(
                rows: [
                  for (final p in topProducts.take(10))
                    _dashboardProductPanelRow(Map<String, dynamic>.from(p as Map)),
                ],
              ),
            if (series.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(_t('acc_revenue_trend'), style: _sectionTitleStyle()),
              const SizedBox(height: 8),
              SizedBox(
                height: 160,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: series.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final m = Map<String, dynamic>.from(series[i] as Map);
                    final rev = (m['revenue'] as num?)?.toInt() ?? 0;
                    final maxRev = series
                        .map((e) => ((e as Map)['revenue'] as num?)?.toInt() ?? 0)
                        .fold<int>(1, (a, b) => a > b ? a : b);
                    return Container(
                      width: 72,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: RegaColors.orangeSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: RegaColors.orangeBorder),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: (rev / maxRev).clamp(0.05, 1),
                                child: Container(
                                  width: 28,
                                  decoration: BoxDecoration(
                                    color: RegaColors.orange,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tx('${m['day']}'.split('T').first.split('-').last),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildShops() {
    final padH = AdminBreakpoints.pagePadH(context);
    final surfaces = AdminSurfaces.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(padH),
                child: TextField(
                  controller: _shopSearchCtrl,
                  decoration: InputDecoration(
                    hintText: _t('acc_search_shop'),
                    filled: true,
                    fillColor: surfaces.mutedFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: surfaces.hairline)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: surfaces.hairline)),
                  ),
                  onSubmitted: (_) => _loadAll(),
                ),
              ),
            ),
            if (_shops.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(padH),
                    child: Text(_t('acc_no_shops'), textAlign: TextAlign.center),
                  ),
                ),
              )
            else if (compact)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
                sliver: SliverList.separated(
                  itemCount: _shops.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _shopListCompactCard(Map<String, dynamic>.from(_shops[i] as Map), surfaces),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
                sliver: SliverToBoxAdapter(
                  child: _accPanelTable(
                    rows: [
                      for (final raw in _shops)
                        _shopListPanelRow(Map<String, dynamic>.from(raw as Map)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _periodLabel([String? period]) {
    return switch (period ?? _period) {
      'today' || 'day' || 'daily' => _t('acc_period_today'),
      'week' || 'weekly' => _t('acc_period_week'),
      'month' || 'monthly' => _t('acc_period_month'),
      'year' || 'yearly' => _t('acc_period_year'),
      final other => other,
    };
  }

  /// Same bounds the accounting API uses when `from` / `to` are not stored yet.
  ({String from, String to}) _periodBounds([String? period]) {
    final now = DateTime.now();
    late DateTime start;
    late DateTime end;
    switch (period ?? _period) {
      case 'today':
      case 'day':
      case 'daily':
        start = DateTime(now.year, now.month, now.day);
        end = start;
      case 'week':
      case 'weekly':
        start = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
        end = start.add(const Duration(days: 6));
      case 'year':
      case 'yearly':
        start = DateTime(now.year, 1, 1);
        end = DateTime(now.year, 12, 31);
      default:
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 0);
    }
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return (from: fmt(start), to: fmt(end));
  }

  String _loc(String value) => AppStrings.digits(value, _lang);

  String _money(num? value) => _loc(formatIqd(value, lang: _lang));

  String _printWhen(Object? raw, {bool withTime = false}) {
    final parsed = AppStrings.parseDate(raw);
    if (parsed == null) {
      final s = raw?.toString().trim() ?? '';
      if (s.isEmpty || s == 'null') return '—';
      return _loc(s);
    }
    final rawText = raw?.toString() ?? '';
    final hasTime = rawText.contains(':') || rawText.contains('T');
    return AppStrings.formatDate(parsed, _lang, withTime: withTime && hasTime);
  }

  ShopStatementPrintData _shopStatementData(Map<String, dynamic> detail) {
    final shop = Map<String, dynamic>.from(detail['shop'] as Map? ?? {});
    final summary = Map<String, dynamic>.from(detail['summary'] as Map? ?? {});
    final orders = (detail['orders'] as List?) ?? [];
    final products = (detail['product_breakdown'] as List?) ?? [];
    final daily = (detail['daily_breakdown'] as List?) ?? [];
    final pct = summary['admin_commission_percentage'] ?? 20;
    final todayOwed = (summary['today_admin_owed'] as num?)?.toInt() ?? 0;
    final todayGross = (summary['today_gross_profit'] as num?)?.toInt() ?? 0;
    final todaySales = (summary['today_sales'] as num?)?.toInt() ?? 0;
    final lang = _lang == 'ckb' ? 'ku' : _lang;
    final range = Map<String, dynamic>.from(detail['range'] as Map? ?? {});
    final periodKey = range['period']?.toString().trim().isNotEmpty == true
        ? range['period'].toString()
        : _period;
    final periodName = _periodLabel(periodKey);
    final bounds = _periodBounds(periodKey);
    final from = (range['from']?.toString().trim().isNotEmpty ?? false) ? range['from'].toString() : bounds.from;
    final to = (range['to']?.toString().trim().isNotEmpty ?? false) ? range['to'].toString() : bounds.to;
    final periodOwed = (summary['admin_owed'] as num?) ?? (summary['admin_earnings'] as num?) ?? todayOwed;
    final periodSales = (summary['total_sales'] as num?) ?? todaySales;
    final periodProfit = (summary['gross_profit'] as num?) ?? todayGross;
    final now = DateTime.now();
    String section(String title) => _tp('acc_print_section', {'title': title, 'period': periodName});

    return ShopStatementPrintData(
      rtl: lang != 'en',
      langCode: lang,
      brandName: _t('acc_print_brand'),
      shopName: _loc(_localizedStoreName(shop)),
      periodLine: _loc(
        '${_tp('acc_print_period', {'period': periodName})} · ${_tp('acc_report_range', {'from': _printWhen(from), 'to': _printWhen(to)})}',
      ),
      printedLine: _tp('acc_printed_on', {'date': AppStrings.formatDate(now, _lang, withTime: true)}),
      todayTitle: _tp('acc_print_owed_title', {'period': periodName}),
      todayAmount: _money(periodOwed),
      todayMeta: _loc(_tp('acc_print_period_meta', {
        'sales': formatIqd(periodSales, lang: _lang),
        'profit': formatIqd(periodProfit, lang: _lang),
        'pct': '$pct',
      })),
      example: _loc(_t('acc_example_formula')),
      chips: [
        ShopStatementPair(_t('acc_chip_sales_period'), _money(summary['total_sales'] as num?)),
        ShopStatementPair(_t('acc_chip_cost'), _money(summary['total_product_costs'] as num?)),
        ShopStatementPair(_t('acc_chip_profit'), _money(summary['gross_profit'] as num?)),
        ShopStatementPair(
          _loc(_tp('acc_chip_admin_owed_pct', {'pct': '$pct'})),
          _money(summary['admin_earnings'] as num?),
        ),
        ShopStatementPair(_t('acc_chip_seller_share'), _money(summary['seller_earnings'] as num?)),
        ShopStatementPair(_t('acc_chip_refunds'), _money(summary['refunds'] as num?)),
      ],
      tables: [
        ShopStatementTable(
          title: section(_t('acc_daily_owed_title')),
          emptyText: _t('acc_no_completed_sales'),
          headers: [
            _t('acc_col_day'),
            _t('acc_chip_sales'),
            _t('acc_chip_profit'),
            _t('acc_col_orders'),
            _t('acc_for_admin'),
          ],
          ltrColumns: const {0, 1, 2, 3, 4},
          rows: [
            for (final raw in daily)
              () {
                final m = Map<String, dynamic>.from(raw as Map);
                return [
                  _printWhen(m['day']),
                  _money(m['sales'] as num?),
                  _money(m['gross_profit'] as num?),
                  _loc('${m['orders_count'] ?? 0}'),
                  _money(m['admin_owed'] as num?),
                ];
              }(),
          ],
        ),
        ShopStatementTable(
          title: section(_t('acc_products')),
          emptyText: _t('acc_print_empty'),
          headers: [
            _t('acc_col_product'),
            _t('acc_col_admin_share'),
            _t('acc_chip_profit'),
          ],
          ltrColumns: const {1, 2},
          rows: [
            for (final raw in products)
              () {
                final m = Map<String, dynamic>.from(raw as Map);
                return [
                  _loc(tx(m['product_name']?.toString() ?? '')),
                  _money(m['admin_share'] as num?),
                  _money(m['gross_profit'] as num?),
                ];
              }(),
          ],
        ),
        ShopStatementTable(
          title: section(_t('acc_order_history')),
          emptyText: _t('acc_print_empty'),
          headers: [
            _t('acc_col_order'),
            _t('acc_col_status'),
            _t('acc_col_date'),
            _t('acc_col_amount'),
          ],
          ltrColumns: const {0, 2, 3},
          rows: [
            for (final raw in orders)
              () {
                final m = Map<String, dynamic>.from(raw as Map);
                return [
                  _loc(m['order_number']?.toString() ?? _tp('acc_order_number_fallback', {'id': '${m['id']}'})),
                  AppStrings.statusLabel('${m['status'] ?? ''}', _lang),
                  _printWhen(m['created_at'], withTime: true),
                  _money(m['admin_profit_amount'] as num?),
                ];
              }(),
          ],
        ),
      ],
    );
  }

  bool _printingShop = false;

  Future<Map<String, dynamic>> _detailForPrint(Map<String, dynamic> detail) async {
    final shop = Map<String, dynamic>.from(detail['shop'] as Map? ?? {});
    final rawId = shop['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId');
    if (id == null) return detail;
    return widget.api.getAccountingShop(id, period: _period);
  }

  Future<void> _printShopDetail(Map<String, dynamic> detail) async {
    if (_printingShop) return;
    _printingShop = true;
    try {
      Map<String, dynamic> source = detail;
      try {
        source = await _detailForPrint(detail);
      } catch (_) {}
      await printShopStatement(_shopStatementData(source));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('acc_print_fail'))),
      );
    } finally {
      _printingShop = false;
    }
  }

  void _showShopDetail(Map<String, dynamic> detail) {
    final shop = Map<String, dynamic>.from(detail['shop'] as Map? ?? {});
    final summary = Map<String, dynamic>.from(detail['summary'] as Map? ?? {});
    final orders = (detail['orders'] as List?) ?? [];
    final products = (detail['product_breakdown'] as List?) ?? [];
    final daily = (detail['daily_breakdown'] as List?) ?? [];
    final pct = summary['admin_commission_percentage'] ?? 20;
    final todayOwed = (summary['today_admin_owed'] as num?)?.toInt() ?? 0;
    final todayGross = (summary['today_gross_profit'] as num?)?.toInt() ?? 0;
    final todaySales = (summary['today_sales'] as num?)?.toInt() ?? 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 720),
      builder: (ctx) {
        var printing = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.9,
            builder: (_, scroll) => ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(ctx).bottom),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        _localizedStoreName(shop),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: printing
                          ? null
                          : () async {
                              setSheetState(() => printing = true);
                              await _printShopDetail(detail);
                              if (ctx.mounted) setSheetState(() => printing = false);
                            },
                      icon: printing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.print_rounded, size: 18),
                      label: Text(_t('acc_print'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      style: FilledButton.styleFrom(
                        backgroundColor: RegaColors.orange,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: RegaColors.orange.withValues(alpha: 0.7),
                        disabledForegroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: RC.bg(Color(0xFFECFDF5)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: RC.bg(Color(0xFF86EFAC))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_t('acc_today_owed_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      formatIqd(todayOwed, lang: _lang),
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF166534))),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _tp('acc_today_sales_meta', {
                      'sales': formatIqd(todaySales, lang: _lang),
                      'profit': formatIqd(todayGross, lang: _lang),
                      'pct': '$pct',
                    }),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _t('acc_example_formula'),
                    style: TextStyle(fontSize: 11.5, color: RC.fg(Colors.grey.shade700), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _chip(_t('acc_chip_sales_period'), formatIqd(summary['total_sales'] as num?, lang: _lang)),
                _chip(_t('acc_chip_cost'), formatIqd(summary['total_product_costs'] as num?, lang: _lang)),
                _chip(_t('acc_chip_profit'), formatIqd(summary['gross_profit'] as num?, lang: _lang)),
                _chip(
                  _tp('acc_chip_admin_owed_pct', {'pct': '$pct'}),
                  formatIqd(summary['admin_earnings'] as num?, lang: _lang),
                ),
                _chip(_t('acc_chip_seller_share'), formatIqd(summary['seller_earnings'] as num?, lang: _lang)),
                _chip(_t('acc_chip_refunds'), formatIqd(summary['refunds'] as num?, lang: _lang)),
              ],
            ),
            const SizedBox(height: 18),
            Text(_t('acc_daily_owed_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            if (daily.isEmpty)
              Text(_t('acc_no_completed_sales'), style: TextStyle(color: RC.fg(Colors.grey.shade600)))
            else
              ...daily.map((d) {
                final m = Map<String, dynamic>.from(d as Map);
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('${m['day']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    _tp('acc_daily_row_meta', {
                      'sales': formatIqd(m['sales'] as num?, lang: _lang),
                      'profit': formatIqd(m['gross_profit'] as num?, lang: _lang),
                      'orders': '${m['orders_count'] ?? 0}',
                    }),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatIqd(m['admin_owed'] as num?, lang: _lang),
                        style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF166534))),
                      ),
                      Text(_t('acc_for_admin'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 16),
            Text(_t('acc_products'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ...products.map((p) {
              final m = Map<String, dynamic>.from(p as Map);
              return ListTile(
                dense: true,
                title: Text(tx(m['product_name']?.toString() ?? ''), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  _tp('acc_admin_share', {
                    'amount': formatIqd(m['admin_share'] as num?, lang: _lang),
                  }),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(formatIqd(m['gross_profit'] as num?, lang: _lang)),
              );
            }),
            const SizedBox(height: 8),
            Text(_t('acc_order_history'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ...orders.map((o) {
              final m = Map<String, dynamic>.from(o as Map);
              final status = AppStrings.statusLabel('${m['status'] ?? ''}', _lang);
              return ListTile(
                dense: true,
                title: Text(m['order_number']?.toString() ?? '#${m['id']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('$status · ${m['created_at']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Text(formatIqd(m['admin_profit_amount'] as num?, lang: _lang)),
              );
            }),
          ],
        ),
      ),
        );
      },
    );
  }

  Widget _chip(String label, String value) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: surfaces.chipFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: surfaces.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: surfaces.textTertiary),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w900, color: surfaces.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildOrders() {
    final padH = AdminBreakpoints.pagePadH(context);
    final surfaces = AdminSurfaces.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final availW = (constraints.maxWidth - padH * 2) > 200 ? (constraints.maxWidth - padH * 2) : 200.0;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(padH),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: compact ? availW : 220,
                      child: TextField(
                        controller: _orderSearchCtrl,
                        decoration: InputDecoration(
                          hintText: _t('acc_order_search_hint'),
                          isDense: true,
                          filled: true,
                          fillColor: surfaces.mutedFill,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: surfaces.hairline)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: surfaces.hairline)),
                        ),
                        onSubmitted: (_) => _loadAll(),
                      ),
                    ),
                    SizedBox(
                      width: compact ? availW : 220,
                      child: DropdownButton<String>(
                        value: _orderStatus,
                        isExpanded: true,
                        items: [
                          DropdownMenuItem(
                            value: 'all',
                            child: Text(_t('acc_status_all'), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem(
                            value: 'delivered',
                            child: Text(AppStrings.statusLabel('delivered', _lang), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem(
                            value: 'cancelled',
                            child: Text(AppStrings.statusLabel('cancelled', _lang), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem(
                            value: 'pending',
                            child: Text(AppStrings.statusLabel('pending', _lang), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                        onChanged: (v) {
                          setState(() => _orderStatus = v ?? 'all');
                          _loadAll();
                        },
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _loadAll,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: surfaces.textPrimary,
                        side: BorderSide(color: surfaces.hairline),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(_t('acc_filter'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
            if (_orders.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(padH),
                    child: Text(_t('acc_no_orders'), textAlign: TextAlign.center),
                  ),
                ),
              )
            else if (compact)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
                sliver: SliverList.separated(
                  itemCount: _orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _orderListCompactCard(Map<String, dynamic>.from(_orders[i] as Map), surfaces),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
                sliver: SliverToBoxAdapter(
                  child: _accPanelTable(
                    rows: [
                      for (final raw in _orders)
                        _orderListPanelRow(Map<String, dynamic>.from(raw as Map)),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _showOrderDetail(Map<String, dynamic> detail) {
    final order = Map<String, dynamic>.from(detail['order'] as Map? ?? {});
    final items = (detail['items'] as List?) ?? [];
    final status = AppStrings.statusLabel('${order['order_status'] ?? ''}', _lang);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 720),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(ctx).bottom),
          children: [
            Text(order['order_number']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            Text('${tx(order['shop_name']?.toString() ?? '')} · $status'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip(_t('acc_chip_sales'), formatIqd(order['total_sales'] as num?, lang: _lang)),
                _chip(_t('acc_chip_cost'), formatIqd(order['product_costs'] as num?, lang: _lang)),
                _chip(_t('acc_chip_profit'), formatIqd(order['gross_profit'] as num?, lang: _lang)),
                _chip(_t('acc_chip_admin'), formatIqd(order['admin_earnings'] as num?, lang: _lang)),
                _chip(_t('acc_chip_seller'), formatIqd(order['seller_earnings'] as num?, lang: _lang)),
              ],
            ),
            const SizedBox(height: 16),
            Text(_t('acc_items_snapshot'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ...items.map((it) {
              final m = Map<String, dynamic>.from(it as Map);
              return ListTile(
                title: Text(tx('${m['product_name']} × ${m['quantity']}'), maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  _tp('acc_item_row_meta', {
                    'cost': formatIqd(m['cost_price'] as num?, lang: _lang),
                    'sell': formatIqd(m['selling_price'] as num?, lang: _lang),
                    'pct': '${m['commission_percentage'] ?? ''}',
                  }),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(formatIqd(m['admin_share'] as num?, lang: _lang)),
              );
            }),
            const SizedBox(height: 12),
            if (order['order_status'] == 'delivered')
              ElevatedButton(
                onPressed: () async {
                  final id = order['id'] as int?;
                  if (id == null) return;
                  await widget.api.refundAccountingOrder(id, full: true, reason: _t('acc_full_refund'));
                  if (!mounted) return;
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadAll();
                },
                style: ElevatedButton.styleFrom(backgroundColor: RegaColors.crimson, foregroundColor: RC.fg(Colors.white)),
                child: Text(_t('acc_full_refund')),
              ),
          ],
        ),
      ),
    );
  }

  num _rateForSettingsStore(List<dynamic> stores, int? storeId, {required Object? fallback}) {
    if (storeId != null) {
      for (final raw in stores) {
        final m = Map<String, dynamic>.from(raw as Map);
        if (m['id'] == storeId) {
          return (m['commission_rate'] as num?) ?? (fallback as num? ?? 20);
        }
      }
    }
    return (fallback as num?) ?? 20;
  }

  void _selectSettingsStore(int? storeId) {
    final rate = _rateForSettingsStore(
      _settingsStores,
      storeId,
      fallback: _settings['default_commission_percentage'] ?? _settings['commission_percentage'] ?? 20,
    );
    setState(() {
      _settingsStoreId = storeId;
      _commissionCtrl.text = '$rate';
    });
  }

  Widget _buildSettings() {
    final history = (_settings['history'] as List?) ?? [];
    final pct = double.tryParse(_commissionCtrl.text.trim()) ?? 20;
    const exampleProfit = 2000;
    final exampleAdmin = (exampleProfit * pct / 100).round();
    final exampleSeller = exampleProfit - exampleAdmin;
    final globalPct = '${_settings['default_commission_percentage'] ?? _settings['commission_percentage'] ?? 20}';
    final selectedStoreName = () {
      if (_settingsStoreId == null) return null;
      for (final raw in _settingsStores) {
        final m = Map<String, dynamic>.from(raw as Map);
        if (m['id'] == _settingsStoreId) return _localizedStoreName(m);
      }
      return null;
    }();
    final vendorLabel = selectedStoreName ?? _t('acc_vendor_fallback');

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: EdgeInsets.all(AdminBreakpoints.pagePadH(context)),
          children: [
            Text(
              _t('acc_settings_title'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AdminSurfaces.of(context).textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              key: ValueKey('commission-store-${_settingsStoreId ?? 'global'}'),
              initialValue: _settingsStoreId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _t('acc_vendor_store'),
                helperText: _t('acc_vendor_helper'),
              ),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(
                    _tp('acc_global_rate_option', {'pct': globalPct}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ..._settingsStores.map((raw) {
                  final m = Map<String, dynamic>.from(raw as Map);
                  final id = m['id'] as int?;
                  final name = _localizedStoreName(m);
                  final rate = m['commission_rate'] ?? 20;
                  return DropdownMenuItem<int?>(
                    value: id,
                    child: Text(
                      '$name — $rate%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
              onChanged: _selectSettingsStore,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _commissionCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _settingsStoreId == null
                    ? _t('acc_global_rate_label')
                    : _tp('acc_vendor_rate_label', {'name': vendorLabel}),
                helperText: _t('acc_rate_helper'),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminSurfaces.of(context).chipFill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AdminSurfaces.of(context).hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _settingsStoreId == null
                        ? _t('acc_example_global')
                        : _tp('acc_example_vendor', {'name': vendorLabel}),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _tp('acc_example_gross', {'amount': formatIqd(exampleProfit, lang: _lang)}),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    _tp('acc_example_rate', {
                      'pct': pct.toStringAsFixed(pct == pct.roundToDouble() ? 0 : 1),
                    }),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _tp('acc_example_admin_gets', {'amount': formatIqd(exampleAdmin, lang: _lang)}),
                    style: TextStyle(fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF166534)), fontSize: 15),
                  ),
                  Text(
                    _tp('acc_example_seller_keeps', {'amount': formatIqd(exampleSeller, lang: _lang)}),
                    style: TextStyle(fontWeight: FontWeight.w800, color: RC.fg(Color(0xFFB45309))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () async {
                final value = double.tryParse(_commissionCtrl.text.trim());
                if (value == null || value < 0 || value > 100) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(_t('acc_rate_invalid')), backgroundColor: RegaColors.crimson),
                  );
                  return;
                }
                final note = _settingsStoreId == null ? _t('acc_note_global') : _t('acc_note_vendor');
                await widget.api.updateProfitSettings(
                  value,
                  storeId: _settingsStoreId,
                  note: note,
                );
                await _loadAll();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _settingsStoreId == null
                          ? _t('acc_saved_global')
                          : _tp('acc_saved_vendor', {'name': vendorLabel}),
                    ),
                    backgroundColor: RegaColors.emerald,
                  ),
                );
              },
              child: Text(_t('save')),
            ),
            const SizedBox(height: 24),
            Text(
              _t('acc_history_title'),
              style: TextStyle(fontWeight: FontWeight.w900, color: AdminSurfaces.of(context).textPrimary),
            ),
            const SizedBox(height: 8),
            if (history.isEmpty)
              Text(
                _t('acc_no_chart_data'),
                style: TextStyle(color: AdminSurfaces.of(context).textSecondary, fontWeight: FontWeight.w600),
              )
            else
              _accPanelTable(
                rows: [
                  for (final h in history)
                    _settingsHistoryPanelRow(Map<String, dynamic>.from(h as Map)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Map known system notes so history stays in the active UI language.
  String _localizeHistoryNote(String note) {
    if (note.isEmpty) return '';
    final lower = note.toLowerCase();
    if (lower.contains('global') ||
        note.contains('ڕێژەی گشتی') ||
        note.contains('النسبة العامة') ||
        note.contains('Initial global')) {
      return _t('acc_note_global');
    }
    if (lower.contains('store') ||
        lower.contains('vendor') ||
        note.contains('دوکان') ||
        note.contains('المتجر') ||
        note.contains('کۆمیسیۆن')) {
      return _t('acc_note_vendor');
    }
    // Avoid mixing languages: hide opaque foreign notes in the UI chrome.
    final lang = _lang == 'ckb' ? 'ku' : _lang;
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(note);
    final hasLatin = RegExp(r'[A-Za-z]').hasMatch(note);
    if (lang == 'en' && hasArabic) return _t('acc_note_global');
    if (lang != 'en' && hasLatin && !hasArabic) {
      if (lower.contains('updated') || lower.contains('initial')) {
        return lower.contains('store') || lower.contains('vendor')
            ? _t('acc_note_vendor')
            : _t('acc_note_global');
      }
    }
    return note;
  }

  Future<void> _downloadReportCsv() async {
    if (_exportingCsv) return;
    setState(() => _exportingCsv = true);
    try {
      final file = await widget.api.downloadAccountingReportCsv(period: _period);
      triggerBrowserDownload(file.bytes, file.fileName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tp('acc_export_ok', {'name': file.fileName}))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_t('acc_export_fail')}: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingCsv = false);
    }
  }

  Future<void> _downloadReportDiagram() async {
    if (_exportingPng) return;
    final boundary = _reportChartsKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('acc_no_chart_data'))),
      );
      return;
    }
    setState(() => _exportingPng = true);
    try {
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) throw StateError('png encode failed');
      final bytes = Uint8List.view(byteData.buffer);
      final name = 'rega_accounting_${_period}_${DateTime.now().millisecondsSinceEpoch}.png';
      triggerBrowserDownload(bytes, name);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tp('acc_export_ok', {'name': name}))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_t('acc_export_fail')}: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingPng = false);
    }
  }

  Widget _buildReports() {
    final surfaces = AdminSurfaces.of(context);
    final periodLabel = switch (_report['period'] ?? _period) {
      'today' || 'day' || 'daily' => _t('acc_period_today'),
      'week' || 'weekly' => _t('acc_period_week'),
      'month' || 'monthly' => _t('acc_period_month'),
      'year' || 'yearly' => _t('acc_period_year'),
      final other => '$other',
    };
    final series = (_dash['series'] as List?) ?? const [];
    final byShop = (_dash['profit_by_shop'] as List?) ?? const [];
    final reportTiles = <Widget>[
      _accKpiTile(
        title: _t('acc_kpi_revenue'),
        value: formatIqd(_report['total_revenue'] as num?, lang: _lang),
        icon: Icons.payments,
        iconBg: RC.bg(const Color(0xFFFFEDD5)),
        iconColor: RC.fg(const Color(0xFFEA580C)),
      ),
      _accKpiTile(
        title: _t('acc_chip_cost'),
        value: formatIqd(_report['total_costs'] as num?, lang: _lang),
        icon: Icons.inventory,
        iconBg: RC.bg(const Color(0xFFF3E8FF)),
        iconColor: RC.fg(const Color(0xFF9333EA)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_gross_profit'),
        value: formatIqd(_report['gross_profit'] as num?, lang: _lang),
        icon: Icons.trending_up,
        iconBg: RC.bg(const Color(0xFFDCFCE7)),
        iconColor: RC.fg(const Color(0xFF16A34A)),
      ),
      _accKpiTile(
        title: _t('acc_kpi_admin_profit'),
        value: formatIqd(_report['admin_earnings'] as num?, lang: _lang),
        icon: Icons.account_balance,
        iconBg: RC.bg(const Color(0xFFECFDF5)),
        iconColor: RC.fg(RegaColors.forestGreen),
      ),
      _accKpiTile(
        title: _t('acc_kpi_seller_profit'),
        value: formatIqd(_report['seller_earnings'] as num?, lang: _lang),
        icon: Icons.store,
        iconBg: RC.bg(const Color(0xFFFFEDD5)),
        iconColor: RC.fg(RegaColors.goldDark),
      ),
      _accKpiTile(
        title: _t('acc_kpi_orders_short'),
        value: '${_report['total_orders'] ?? 0}',
        icon: Icons.receipt,
        iconBg: RC.bg(const Color(0xFFEFF6FF)),
        iconColor: RC.fg(const Color(0xFF2563EB)),
      ),
    ];

    return ListView(
      padding: EdgeInsets.all(AdminBreakpoints.pagePadH(context)),
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final stack = c.maxWidth < 520;
            final exportRow = Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: stack ? WrapAlignment.start : WrapAlignment.end,
              children: [
                FilledButton(
                  onPressed: _exportingCsv ? null : _downloadReportCsv,
                  style: FilledButton.styleFrom(
                    backgroundColor: RegaColors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _exportingCsv
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_t('acc_download_csv'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
                OutlinedButton(
                  onPressed: _exportingPng ? null : _downloadReportDiagram,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: surfaces.textPrimary,
                    side: BorderSide(color: surfaces.hairline),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _exportingPng
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: surfaces.textSecondary),
                        )
                      : Text(_t('acc_download_diagram'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ],
            );
            final title = Text(
              _tp('acc_report_title', {'period': periodLabel}),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: surfaces.textPrimary),
            );
            if (stack) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: 10),
                  exportRow,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                exportRow,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final gap = adminKpiGap(c.maxWidth);
            final cols = adminKpiCols(c.maxWidth);
            final cardWidth = AdminBreakpoints.cardWidth(c.maxWidth, cols, gap);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final tile in reportTiles)
                  SizedBox(width: cardWidth, child: tile),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Text(
          _t('acc_charts_title'),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: surfaces.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        RepaintBoundary(
          key: _reportChartsKey,
          child: ColoredBox(
            color: surfaces.canvas,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildReportTrendChartCard(series),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final stack = c.maxWidth < 900;
                    final pie = _buildReportProfitPieCard();
                    final bars = _buildReportShopBarsCard(byShop);
                    if (stack) {
                      return Column(
                        children: [
                          pie,
                          const SizedBox(height: 12),
                          bars,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: pie),
                        const SizedBox(width: 12),
                        Expanded(child: bars),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _tp('acc_report_range', {
            'from': _formatReportDate(_report['from']),
            'to': _formatReportDate(_report['to']),
          }),
          style: TextStyle(color: surfaces.textSecondary),
        ),
      ],
    );
  }

  String _formatReportDate(dynamic raw) {
    if (raw == null) return '—';
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed == null) return raw.toString();
    final local = parsed.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  Widget _reportChartShell({required String title, required Widget child, double height = 260}) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surfaces.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: surfaces.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(height: height, child: child),
        ],
      ),
    );
  }

  Widget _buildReportTrendChartCard(List series) {
    final surfaces = AdminSurfaces.of(context);
    if (series.isEmpty) {
      return _reportChartShell(
        title: _t('acc_revenue_trend'),
        child: Center(
          child: Text(_t('acc_no_chart_data'), style: TextStyle(color: surfaces.textSecondary)),
        ),
      );
    }

    final revenueSpots = <FlSpot>[];
    final adminSpots = <FlSpot>[];
    final sellerSpots = <FlSpot>[];
    final labels = <String>[];
    double maxY = 1;
    for (var i = 0; i < series.length; i++) {
      final m = Map<String, dynamic>.from(series[i] as Map);
      final rev = (m['revenue'] as num?)?.toDouble() ?? 0;
      final admin = (m['admin_profit'] as num?)?.toDouble() ?? 0;
      final seller = (m['seller_profit'] as num?)?.toDouble() ?? 0;
      revenueSpots.add(FlSpot(i.toDouble(), rev));
      adminSpots.add(FlSpot(i.toDouble(), admin));
      sellerSpots.add(FlSpot(i.toDouble(), seller));
      if (rev > maxY) maxY = rev;
      if (admin > maxY) maxY = admin;
      if (seller > maxY) maxY = seller;
      final day = m['day']?.toString() ?? '';
      labels.add(day.length >= 10 ? day.substring(5, 10) : day);
    }

    LineChartBarData line(List<FlSpot> spots, Color color) => LineChartBarData(
          spots: spots,
          isCurved: true,
          color: color,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(show: spots.length <= 14),
          belowBarData: BarAreaData(show: false),
        );

    return _reportChartShell(
      title: _t('acc_revenue_trend'),
      height: 280,
      child: Column(
        children: [
          Expanded(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (series.length - 1).clamp(0, 9999).toDouble(),
                minY: 0,
                maxY: maxY * 1.15,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(color: surfaces.hairline, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (value, meta) {
                        if (value <= 0 || value == meta.max) return const SizedBox.shrink();
                        final short = value >= 1000 ? '${(value / 1000).toStringAsFixed(0)}k' : value.toStringAsFixed(0);
                        return _chartAxisLabel(short);
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (series.length / 6).clamp(1, 30).toDouble(),
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        if (i < 0 || i >= labels.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: _chartAxisLabel(labels[i]),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touched) => touched.map((t) {
                      final label = switch (t.barIndex) {
                        0 => _t('acc_kpi_revenue'),
                        1 => _t('acc_kpi_admin_profit'),
                        _ => _t('acc_kpi_seller_profit'),
                      };
                      return LineTooltipItem(
                        '$label\n${formatIqd(t.y, lang: _lang)}',
                        const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
                      );
                    }).toList(),
                  ),
                ),
                lineBarsData: [
                  line(revenueSpots, RegaColors.orange),
                  line(adminSpots, RegaColors.forestGreen),
                  line(sellerSpots, RegaColors.goldDark),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _legendDot(RegaColors.orange, _t('acc_kpi_revenue')),
              _legendDot(RegaColors.forestGreen, _t('acc_kpi_admin_profit')),
              _legendDot(RegaColors.goldDark, _t('acc_kpi_seller_profit')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    final surfaces = AdminSurfaces.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(
          tx(label),
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.2, color: surfaces.textSecondary),
        ),
      ],
    );
  }

  Widget _buildReportProfitPieCard() {
    final surfaces = AdminSurfaces.of(context);
    final admin = (_report['admin_earnings'] as num?)?.toDouble() ?? 0;
    final seller = (_report['seller_earnings'] as num?)?.toDouble() ?? 0;
    final costs = (_report['total_costs'] as num?)?.toDouble() ?? 0;
    final total = admin + seller + costs;
    if (total <= 0) {
      return _reportChartShell(
        title: _t('acc_profit_split'),
        child: Center(
          child: Text(_t('acc_no_chart_data'), style: TextStyle(color: surfaces.textSecondary)),
        ),
      );
    }

    final sections = <PieChartSectionData>[
      PieChartSectionData(
        value: admin,
        color: RegaColors.forestGreen,
        radius: 52,
        title: '',
      ),
      PieChartSectionData(
        value: seller,
        color: RegaColors.goldDark,
        radius: 52,
        title: '',
      ),
      PieChartSectionData(
        value: costs,
        color: RegaColors.purple,
        radius: 52,
        title: '',
      ),
    ];

    return _reportChartShell(
      title: _t('acc_profit_split'),
      height: 280,
      child: Column(
        children: [
          Expanded(
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 42,
                sections: sections,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _legendDot(RegaColors.forestGreen, '${_t('acc_kpi_admin_profit')}: ${formatIqd(admin, lang: _lang)}'),
              _legendDot(RegaColors.goldDark, '${_t('acc_kpi_seller_profit')}: ${formatIqd(seller, lang: _lang)}'),
              _legendDot(RegaColors.purple, '${_t('acc_chip_cost')}: ${formatIqd(costs, lang: _lang)}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReportShopBarsCard(List byShop) {
    final surfaces = AdminSurfaces.of(context);
    final top = byShop.take(8).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (top.isEmpty) {
      return _reportChartShell(
        title: _t('acc_shop_bars'),
        child: Center(
          child: Text(_t('acc_no_chart_data'), style: TextStyle(color: surfaces.textSecondary)),
        ),
      );
    }

    double maxY = 1;
    final groups = <BarChartGroupData>[];
    for (var i = 0; i < top.length; i++) {
      final v = (top[i]['admin_earnings'] as num?)?.toDouble() ?? 0;
      if (v > maxY) maxY = v;
      groups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: v,
              width: 14,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              color: RegaColors.orange,
            ),
          ],
        ),
      );
    }

    return _reportChartShell(
      title: _t('acc_shop_bars'),
      height: 280,
      child: BarChart(
        BarChartData(
          maxY: maxY * 1.2,
          barGroups: groups,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(color: surfaces.hairline, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 46,
                getTitlesWidget: (value, meta) {
                  if (value <= 0 || value == meta.max) return const SizedBox.shrink();
                  final short = value >= 1000 ? '${(value / 1000).toStringAsFixed(0)}k' : value.toStringAsFixed(0);
                  return _chartAxisLabel(short);
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= top.length) return const SizedBox.shrink();
                  final name = _localizedStoreName(top[i]);
                  final short = name.length > 10 ? '${name.substring(0, 10)}…' : name;
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      short,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: surfaces.textTertiary),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final name = _localizedStoreName(top[group.x]);
                return BarTooltipItem(
                  '$name\n${formatIqd(rod.toY, lang: _lang)}',
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTransactions() {
    final padH = AdminBreakpoints.pagePadH(context);
    final surfaces = AdminSurfaces.of(context);
    if (_transactions.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(padH),
          child: Text(
            _t('acc_no_refund_tx'),
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, color: surfaces.textSecondary),
          ),
        ),
      );
    }
    final headerStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textSecondary);
    return ListView(
      padding: EdgeInsets.fromLTRB(padH, 14, padH, 24),
      children: [
        Container(
          decoration: surfaces.cardDecoration(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: surfaces.mutedFill,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(bottom: BorderSide(color: surfaces.hairline)),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(_t('acc_tab_transactions'), style: headerStyle)),
                    SizedBox(
                      width: 88,
                      child: Text(_t('acc_chip_admin'), textAlign: TextAlign.end, style: headerStyle),
                    ),
                  ],
                ),
              ),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _transactions.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: surfaces.hairline),
                itemBuilder: (_, i) {
                  final m = Map<String, dynamic>.from(_transactions[i] as Map);
                  final order = m['order'] is Map ? Map<String, dynamic>.from(m['order'] as Map) : <String, dynamic>{};
                  final title = order['order_number']?.toString() ??
                      _tp('acc_order_number_fallback', {'id': '${m['order_id'] ?? ''}'});
                  final adminShare = formatIqd(m['refunded_admin_share'] as num?, lang: _lang);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w900, color: surfaces.textPrimary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _tp('acc_refund_row_meta', {
                                  'sales': formatIqd(m['refunded_sales'] as num?, lang: _lang),
                                  'admin': adminShare,
                                  'reason': '${m['reason'] ?? ''}',
                                  'date': '${m['created_at'] ?? ''}',
                                }),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          adminShare,
                          style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.forestGreen),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  TextStyle _sectionTitleStyle() {
    final surfaces = AdminSurfaces.of(context);
    return TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: surfaces.textPrimary);
  }

  Widget _chartAxisLabel(String text, {double fontSize = 10}) {
    final surfaces = AdminSurfaces.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600, color: surfaces.textTertiary),
      ),
    );
  }

  Widget _accPanelTable({required List<Widget> rows}) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      decoration: surfaces.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: surfaces.hairline),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _accPanelRow({
    required String title,
    String? subtitle,
    required String trailing,
    Color? trailingColor,
    VoidCallback? onTap,
  }) {
    final surfaces = AdminSurfaces.of(context);
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, color: surfaces.textPrimary),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              tx(trailing),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: trailingColor ?? surfaces.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: body),
    );
  }

  Widget _settingsHistoryPanelRow(Map<String, dynamic> m) {
    final storeMap = m['store'] is Map ? Map<String, dynamic>.from(m['store'] as Map) : null;
    final scope = storeMap != null ? _localizedStoreName(storeMap) : _t('acc_global_scope');
    final changer = m['changer'] is Map ? (m['changer'] as Map)['name'] : null;
    final note = _localizeHistoryNote((m['note']?.toString() ?? '').trim());
    return _accPanelRow(
      title: '${m['commission_percentage']}% — $scope',
      subtitle: '$note · ${changer ?? _t('acc_system')} · ${m['created_at'] ?? ''}',
      trailing: '${m['commission_percentage']}%',
    );
  }

  Widget _shopListPanelRow(Map<String, dynamic> m) {
    final metaText = _tp('acc_shop_list_meta', {
      'rate': '${m['commission_rate'] ?? '—'}',
      'orders': '${m['total_orders'] ?? 0}',
      'completed': '${m['completed_orders'] ?? 0}',
      'sales': formatIqd(m['total_sales'] as num?, lang: _lang),
      'profit': formatIqd(m['gross_profit'] as num?, lang: _lang),
    });
    final adminEarn = formatIqd(m['admin_earnings'] as num?, lang: _lang);
    final sellerEarn = formatIqd(m['seller_earnings'] as num?, lang: _lang);
    return _accPanelRow(
      title: _localizedStoreName(m),
      subtitle: '$metaText · ${_t('acc_admin_owed')}: $adminEarn · $sellerEarn',
      trailing: adminEarn,
      trailingColor: RegaColors.forestGreen,
      onTap: () => _openShopFromMap(m),
    );
  }

  Widget _shopListCompactCard(Map<String, dynamic> m, AdminSurfaces surfaces) {
    final shopTitle = _localizedStoreName(m);
    final metaText = _tp('acc_shop_list_meta', {
      'rate': '${m['commission_rate'] ?? '—'}',
      'orders': '${m['total_orders'] ?? 0}',
      'completed': '${m['completed_orders'] ?? 0}',
      'sales': formatIqd(m['total_sales'] as num?, lang: _lang),
      'profit': formatIqd(m['gross_profit'] as num?, lang: _lang),
    });
    final adminEarn = formatIqd(m['admin_earnings'] as num?, lang: _lang);
    final sellerEarn = formatIqd(m['seller_earnings'] as num?, lang: _lang);
    return Material(
      color: surfaces.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openShopFromMap(m),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: surfaces.hairline),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(shopTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(metaText, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: surfaces.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_t('acc_admin_owed'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(adminEarn, style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.forestGreen)),
                      ),
                    ],
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(sellerEarn, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RegaColors.goldDark)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openOrderFromMap(Map<String, dynamic> m) async {
    final id = m['id'] as int?;
    if (id == null) return;
    final detail = await widget.api.getAccountingOrder(id);
    if (!mounted) return;
    _showOrderDetail(detail);
  }

  Widget _orderListPanelRow(Map<String, dynamic> m) {
    final status = AppStrings.statusLabel('${m['order_status'] ?? ''}', _lang);
    final orderTitle = '${m['order_number']} · ${m['shop_name'] ?? ''}';
    final orderSub = _tp('acc_order_row_meta', {
      'status': status,
      'sales': formatIqd(m['total_sales'] as num?, lang: _lang),
      'profit': formatIqd(m['gross_profit'] as num?, lang: _lang),
      'pct': '${m['admin_commission'] ?? ''}',
    });
    return _accPanelRow(
      title: tx(orderTitle),
      subtitle: orderSub,
      trailing: formatIqd(m['admin_earnings'] as num?, lang: _lang),
      trailingColor: RegaColors.forestGreen,
      onTap: () => _openOrderFromMap(m),
    );
  }

  Widget _orderListCompactCard(Map<String, dynamic> m, AdminSurfaces surfaces) {
    final status = AppStrings.statusLabel('${m['order_status'] ?? ''}', _lang);
    final orderTitle = tx('${m['order_number']} · ${m['shop_name'] ?? ''}');
    final orderSub = _tp('acc_order_row_meta', {
      'status': status,
      'sales': formatIqd(m['total_sales'] as num?, lang: _lang),
      'profit': formatIqd(m['gross_profit'] as num?, lang: _lang),
      'pct': '${m['admin_commission'] ?? ''}',
    });
    final adminEarnings = formatIqd(m['admin_earnings'] as num?, lang: _lang);
    return Material(
      color: surfaces.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openOrderFromMap(m),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: surfaces.hairline),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(orderTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(orderSub, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: surfaces.textSecondary)),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(adminEarnings, style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.forestGreen)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openShopFromMap(Map<String, dynamic> m) async {
    final id = m['id'] as int?;
    if (id == null) return;
    final detail = await widget.api.getAccountingShop(id, period: _period);
    if (!mounted) return;
    _showShopDetail(detail);
  }

  Widget _dashboardShopPanelRow(Map<String, dynamic> m) {
    final salesSub = _tp('acc_sales_label', {
      'amount': formatIqd(m['sales'] as num?, lang: _lang),
    });
    return _accPanelRow(
      title: _localizedStoreName(m),
      subtitle: salesSub,
      trailing: formatIqd(m['admin_earnings'] as num?, lang: _lang),
      trailingColor: RegaColors.forestGreen,
      onTap: () => _openShopFromMap(m),
    );
  }

  Widget _dashboardShopCompactRow(Map<String, dynamic> m, AdminSurfaces surfaces) {
    final storeTitle = _localizedStoreName(m);
    final salesSub = _tp('acc_sales_label', {
      'amount': formatIqd(m['sales'] as num?, lang: _lang),
    });
    final adminEarn = formatIqd(m['admin_earnings'] as num?, lang: _lang);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openShopFromMap(m),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surfaces.hairline),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(storeTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(salesSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: surfaces.textSecondary)),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(adminEarn, style: const TextStyle(fontWeight: FontWeight.w900, color: RegaColors.forestGreen)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dashboardProductPanelRow(Map<String, dynamic> m) {
    final prodTitle = m['product_name']?.toString() ?? '—';
    final qtySub = _tp('acc_qty_label', {'qty': '${m['qty_sold'] ?? 0}'});
    return _accPanelRow(
      title: prodTitle,
      subtitle: qtySub,
      trailing: formatIqd(m['gross_profit'] as num?, lang: _lang),
    );
  }

  Widget _dashboardProductCompactRow(Map<String, dynamic> m, AdminSurfaces surfaces) {
    final prodTitle = tx(m['product_name']?.toString() ?? '—');
    final qtySub = _tp('acc_qty_label', {'qty': '${m['qty_sold'] ?? 0}'});
    final grossProfit = formatIqd(m['gross_profit'] as num?, lang: _lang);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: surfaces.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: surfaces.hairline),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(prodTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(qtySub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: surfaces.textSecondary)),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(grossProfit, style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _periodPill(String id, String label) {
    final surfaces = AdminSurfaces.of(context);
    final selected = _period == id;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _loading
            ? null
            : () {
                setState(() => _period = id);
                _loadAll();
              },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? RegaColors.orangeSoft : surfaces.chipFill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? RegaColors.orangeBorder : surfaces.hairline),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? RegaColors.orange : surfaces.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _accKpiTile({
    required String title,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    String? trend,
  }) {
    return AdminKpiTile(
      title: title,
      value: value,
      icon: icon,
      iconBg: iconBg,
      iconColor: iconColor,
      trend: trend,
    );
  }
}
