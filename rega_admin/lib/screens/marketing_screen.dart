import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/services/media_pick_service.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/bulk_delete_bar.dart';
import '../widgets/common_widgets.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
import '../widgets/send_customer_notification_dialog.dart';
enum MarketingMode { all, notifications }

class MarketingScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;
  final MarketingMode mode;
  final int initialTab;

  const MarketingScreen({
    super.key,
    required this.api,
    required this.lang,
    this.mode = MarketingMode.all,
    this.initialTab = 0,
  });

  @override
  State<MarketingScreen> createState() => _MarketingScreenState();
}

class _MarketingScreenState extends State<MarketingScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabCtrl;
  bool _loading = true;
  String? _error;
  List<dynamic> _coupons = [];
  List<dynamic> _banners = [];
  List<dynamic> _notifications = [];
  bool _selectionMode = false;
  final Set<int> _couponSelectedIds = {};
  final Set<int> _bannerSelectedIds = {};
  final Set<int> _notificationSelectedIds = {};
  bool _bulkBusy = false;
  final _couponSearchCtrl = TextEditingController();
  String _couponStatusFilter = 'all';
  String _couponTypeFilter = 'all';

  bool get _notificationsOnly => widget.mode == MarketingMode.notifications;

  @override
  void initState() {
    super.initState();
    if (!_notificationsOnly) {
      _tabCtrl = TabController(
        length: 3,
        vsync: this,
        initialIndex: widget.initialTab.clamp(0, 2),
      );
      _tabCtrl!.addListener(() {
        if (_tabCtrl!.indexIsChanging) return;
        setState(() {
          _selectionMode = false;
          _couponSelectedIds.clear();
          _bannerSelectedIds.clear();
          _notificationSelectedIds.clear();
        });
      });
    }
    _load();
  }

  @override
  void dispose() {
    _tabCtrl?.dispose();
    _couponSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_notificationsOnly) {
        final notifs = await widget.api.getNotifications();
        if (mounted) {
          setState(() {
            _notifications = notifs;
            _notificationSelectedIds.removeWhere(
              (id) => !_notifications.any((n) => (n as Map)['id'] == id),
            );
          });
        }
      } else {
        final results = await Future.wait([
          widget.api.getCoupons(),
          widget.api.getBanners(),
          widget.api.getNotifications(),
        ]);
        if (mounted) {
          setState(() {
            _coupons = results[0];
            _banners = results[1];
            _notifications = results[2];
            _couponSelectedIds.removeWhere(
              (id) => !_coupons.any((c) => (c as Map)['id'] == id),
            );
            _bannerSelectedIds.removeWhere(
              (id) => !_banners.any((b) => (b as Map)['id'] == id),
            );
            _notificationSelectedIds.removeWhere(
              (id) => !_notifications.any((n) => (n as Map)['id'] == id),
            );
          });
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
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

  int get _marketingTab =>
      _notificationsOnly ? 2 : (_tabCtrl?.index ?? 0);

  Set<int> get _activeSelectedIds => switch (_marketingTab) {
        0 => _couponSelectedIds,
        1 => _bannerSelectedIds,
        _ => _notificationSelectedIds,
      };

  List<int> get _couponIds => _coupons.map((c) => (c as Map)['id']).whereType<int>().toList();
  List<int> get _bannerIds => _banners.map((b) => (b as Map)['id']).whereType<int>().toList();
  List<int> get _notificationIds =>
      _notifications.map((n) => (n as Map)['id']).whereType<int>().toList();

  List<int> get _activeListIds => switch (_marketingTab) {
        0 => _couponIds,
        1 => _bannerIds,
        _ => _notificationIds,
      };

  int get _couponActiveCount =>
      _coupons.where((c) => (c as Map)['is_active'] == true).length;

  int get _couponInactiveCount => _coupons.length - _couponActiveCount;

  List<Map<String, dynamic>> get _filteredCoupons {
    final q = _couponSearchCtrl.text.trim().toLowerCase();
    return _coupons
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((c) {
      if (q.isNotEmpty) {
        final code = c['code']?.toString().toLowerCase() ?? '';
        final title = c['title_ku']?.toString().toLowerCase() ?? '';
        if (!code.contains(q) && !title.contains(q)) return false;
      }
      if (_couponStatusFilter == 'active' && c['is_active'] != true) return false;
      if (_couponStatusFilter == 'inactive' && c['is_active'] == true) return false;
      if (_couponTypeFilter != 'all') {
        final t = c['discount_type']?.toString() ?? '';
        if (t != _couponTypeFilter) return false;
      }
      return true;
    }).toList();
  }

  TextStyle get _tableHeaderStyle => TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: AdminSurfaces.of(context).textSecondary,
      );

  String _discountTypeLabel(String? type) {
    switch (type) {
      case 'percentage':
        return tx('ڕێژەی سەدی (%)');
      case 'free_delivery':
        return tx('گەیاندنی بێبەرامبەر (Free Delivery)');
      case 'fixed':
      default:
        return tx('بڕی جێگیر بە دینار (Fixed IQD)');
    }
  }

  String _formatCouponDiscountValue(Map<String, dynamic> c) {
    final type = c['discount_type']?.toString() ?? 'fixed';
  final val = c['discount_value'];
    if (type == 'percentage') {
      return '${val ?? 0}%';
    }
    if (type == 'free_delivery') {
      return '—';
    }
    return formatIqd(val as num?, lang: widget.lang);
  }

  Widget _couponActiveBadge(bool active) {
    final status = active ? 'active' : 'inactive';
    return StatusBadge(status: status, lang: widget.lang);
  }

  Widget _buildMarketingTopHeader() {
    final title = _notificationsOnly
        ? tx('ئاگاداری بۆ ئەپی کڕیار')
        : AppStrings.tr('nav_marketing', widget.lang);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final titleSize = w < 400 ? 18.0 : 22.0;
        final titleBlock = Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: titleSize,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: AdminSurfaces.of(context).textPrimary,
          ),
        );
        final trailing = BulkDeleteBar(
          lang: widget.lang,
          selectionMode: _selectionMode,
          selectedCount: _activeSelectedIds.length,
          totalCount: _activeListIds.length,
          busy: _bulkBusy,
          onToggleSelectionMode: _toggleSelectionMode,
          onSelectAll: _selectAllActive,
          onClearSelection: _clearSelection,
          onDeleteSelected: _runBulkDeleteSelected,
          onDeleteAll: _runBulkDeleteAll,
        );
        if (w < AdminBreakpoints.headerCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock,
              const SizedBox(height: 10),
              trailing,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 12),
            trailing,
          ],
        );
      },
    );
  }

  Widget _buildFilterDropdown({
    required String label,
    required String value,
    required List<String> items,
    required List<String> labels,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tx(label),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AdminSurfaces.of(context).textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AdminSurfaces.of(context).card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AdminSurfaces.of(context).border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AdminSurfaces.of(context).textSecondary),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AdminSurfaces.of(context).textPrimary,
              ),
              items: [
                for (var i = 0; i < items.length; i++)
                  DropdownMenuItem<String>(
                    value: items[i],
                    child: Text(
                      tx(i < labels.length ? labels[i] : items[i]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCouponKpiRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = adminKpiGap(width);
        final cols = width >= 720 ? 3 : (width >= 400 ? 2 : 1);
        final cardWidth = AdminBreakpoints.cardWidth(width, cols, gap);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: cardWidth,
              child: AdminKpiTile(
                title: tx('کۆی کۆدەکان'),
                value: '${_coupons.length}',
                icon: Icons.local_offer_outlined,
                iconBg: RC.bg(const Color(0xFFFFEDD5)),
                iconColor: RC.fg(const Color(0xFFEA580C)),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: AdminKpiTile(
                title: AppStrings.tr('active', widget.lang),
                value: '$_couponActiveCount',
                icon: Icons.check_circle_outline_rounded,
                iconBg: RC.bg(const Color(0xFFDCFCE7)),
                iconColor: RC.fg(const Color(0xFF16A34A)),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: AdminKpiTile(
                title: AppStrings.tr('inactive', widget.lang),
                value: '$_couponInactiveCount',
                icon: Icons.remove_circle_outline_rounded,
                iconBg: RC.bg(const Color(0xFFF1F5F9)),
                iconColor: RC.fg(const Color(0xFF64748B)),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCouponFiltersBar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final gap = 12.0;
        final cols = w < 520 ? 1 : (w < 900 ? 2 : 3);
        final itemWidth = cols == 1 ? w : AdminBreakpoints.cardWidth(w, cols, gap);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: itemWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx('گەڕان'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: RC.fg(const Color(0xFF64748B)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _couponSearchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: tx('کۆد یان ناونیشان'),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _buildFilterDropdown(
                label: AppStrings.tr('customer_status_filter', widget.lang),
                value: _couponStatusFilter,
                items: const ['all', 'active', 'inactive'],
                labels: [
                  AppStrings.tr('all_statuses', widget.lang),
                  AppStrings.tr('active', widget.lang),
                  AppStrings.tr('inactive', widget.lang),
                ],
                onChanged: (v) => setState(() => _couponStatusFilter = v ?? 'all'),
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _buildFilterDropdown(
                label: tx('جۆری داشکاندن'),
                value: _couponTypeFilter,
                items: const ['all', 'fixed', 'percentage', 'free_delivery'],
                labels: [
                  AppStrings.tr('all_statuses', widget.lang),
                  tx('بڕی جێگیر'),
                  tx('ڕێژەی سەدی'),
                  tx('گەیاندنی بێبەرامبەر'),
                ],
                onChanged: (v) => setState(() => _couponTypeFilter = v ?? 'all'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _couponRowActions(Map<String, dynamic> c, {bool compact = false}) {
    final active = c['is_active'] == true;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit_outlined, color: RegaColors.blue, size: 20),
          tooltip: tx('دەستکاریکردن'),
          onPressed: () => _showCouponDialog(existing: c),
        ),
        if (!compact)
          Switch(
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            value: active,
            onChanged: (v) async {
              await widget.api.updateCoupon(c['id'] as int, {'is_active': v});
              _load();
            },
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline, color: RegaColors.crimson),
          onPressed: () async {
            await widget.api.deleteCoupon(c['id'] as int);
            _load();
          },
        ),
      ],
    );
  }

  Widget _buildCouponMobileCard(Map<String, dynamic> c) {
    final surfaces = AdminSurfaces.of(context);
    final itemId = (c['id'] as num?)?.toInt();
    final selected = itemId != null && _couponSelectedIds.contains(itemId);
    final active = c['is_active'] == true;
    return Material(
      color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _selectionMode && itemId != null ? () => _toggleItemSelected(itemId) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectionMode && itemId != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleItemSelected(itemId),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(c['code']?.toString() ?? ''),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tx(c['title_ku']?.toString() ?? ''),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  _couponActiveBadge(active),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tx('${ _discountTypeLabel(c['discount_type']?.toString())} · ${_formatCouponDiscountValue(c)} · بەکارهاتوو: ${c['used_count'] ?? 0}'),
                style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
              ),
              Text(
                tx('کەمترین داواکاری: ${formatIqd(c['min_order_amount'] as num?, lang: widget.lang)}'),
                style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: active,
                onChanged: (v) async {
                  await widget.api.updateCoupon(c['id'] as int, {'is_active': v});
                  _load();
                },
                title: Text(tx('چالاکە'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _couponRowActions(c, compact: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCouponsTableCard(List<Map<String, dynamic>> list) {
    final surfaces = AdminSurfaces.of(context);
    Widget emptyState() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              tx('هیچ کۆدێک نەدۆزرایەوە'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: RC.fg(const Color(0xFF94A3B8)),
              ),
            ),
          ),
        );

    return Container(
      decoration: surfaces.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 820) {
                return Column(
                  children: [
                    if (list.isEmpty) emptyState() else ...list.map(_buildCouponMobileCard),
                  ],
                );
              }
              const tableWidth = 1100.0;
              return Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: surfaces.mutedFill,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                            border: Border(bottom: BorderSide(color: surfaces.hairline)),
                          ),
                          child: Row(
                            children: [
                              SizedBox(width: 100, child: Text(tx('کۆد'), style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(tx('ناونیشان'), style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(tx('جۆری داشکاندن'), style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 96, child: Text(tx('بڕ'), textAlign: TextAlign.center, style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 72, child: Text(tx('بەکارهاتوو'), textAlign: TextAlign.center, style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 110, child: Text(tx('کەمترین داواکاری'), textAlign: TextAlign.center, style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 88, child: Text(AppStrings.tr('col_status', widget.lang), textAlign: TextAlign.center, style: _tableHeaderStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 132, child: Text(AppStrings.tr('col_action', widget.lang), textAlign: TextAlign.end, style: _tableHeaderStyle)),
                            ],
                          ),
                        ),
                        if (list.isEmpty)
                          emptyState()
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: list.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: surfaces.hairline),
                            itemBuilder: (context, index) {
                              final c = list[index];
                              final itemId = (c['id'] as num?)?.toInt();
                              final selected = itemId != null && _couponSelectedIds.contains(itemId);
                              final active = c['is_active'] == true;
                              return Material(
                                color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
                                child: InkWell(
                                  onTap: _selectionMode && itemId != null
                                      ? () => _toggleItemSelected(itemId)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                                    child: Row(
                                      children: [
                                        if (_selectionMode && itemId != null)
                                          Padding(
                                            padding: const EdgeInsetsDirectional.only(end: 8),
                                            child: BulkSelectBadge(
                                              selected: selected,
                                              onChanged: (_) => _toggleItemSelected(itemId),
                                            ),
                                          ),
                                        SizedBox(
                                          width: 100,
                                          child: Text(
                                            tx(c['code']?.toString() ?? ''),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            tx(c['title_ku']?.toString() ?? ''),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            _discountTypeLabel(c['discount_type']?.toString()),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 96,
                                          child: Text(
                                            _formatCouponDiscountValue(c),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 72,
                                          child: Text(
                                            '${c['used_count'] ?? 0}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 110,
                                          child: Text(
                                            formatIqd(c['min_order_amount'] as num?, lang: widget.lang),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 88,
                                          child: Center(child: _couponActiveBadge(active)),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(width: 132, child: _couponRowActions(c)),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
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

  Widget _buildCouponsTab() {
    final filtered = _filteredCoupons;
    final pad = AdminBreakpoints.pagePadH(context);
    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ElevatedButton(
            onPressed: () => _showCouponDialog(),
            child: Text(tx('دروستکردنی کۆدی نوێ')),
          ),
        ),
        const SizedBox(height: 14),
        _buildCouponKpiRow(),
        const SizedBox(height: 14),
        _buildCouponFiltersBar(),
        const SizedBox(height: 14),
        _buildCouponsTableCard(filtered),
      ],
    );
  }

  Widget _buildBannersTab() {
    final pad = AdminBreakpoints.pagePadH(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final useGrid = constraints.maxWidth >= 900;
        final compactBanner = constraints.maxWidth < 680;
        return ListView(
          padding: EdgeInsets.all(pad),
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: ElevatedButton(
                onPressed: () => _showBannerDialog(),
                child: Text(tx('زیادکردنی وێنەی ڕیکلام')),
              ),
            ),
            const SizedBox(height: 14),
            if (_banners.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    tx('هیچ بانەرێک نییە'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: RC.fg(Colors.black54)),
                  ),
                ),
              )
            else if (useGrid && !compactBanner)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.55,
                ),
                itemCount: _banners.length,
                itemBuilder: (_, i) => _buildBannerTile(_banners[i] as Map<String, dynamic>),
              )
            else
              ..._banners.map((raw) => _buildBannerTile(raw as Map<String, dynamic>)),
          ],
        );
      },
    );
  }

  Widget _buildBannerTile(Map<String, dynamic> b) {
    final surfaces = AdminSurfaces.of(context);
    final itemId = (b['id'] as num?)?.toInt();
    final selected = itemId != null && _bannerSelectedIds.contains(itemId);
    final active = b['is_active'] == true;
    final thumb = widget.api.resolveMediaUrl(b['image_url']?.toString());
    final titleStr = b['title_ku']?.toString() ?? '';
    final bannerActions = _bannerRowActions(b);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: surfaces.cardDecoration().copyWith(
          border: selected ? Border.all(color: RegaColors.orange, width: 2) : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _selectionMode && itemId != null ? () => _toggleItemSelected(itemId) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 7,
                    child: Image.network(
                      thumb,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        color: surfaces.chipFill,
                        alignment: Alignment.center,
                        child: Icon(Icons.image_outlined, color: surfaces.textTertiary),
                      ),
                    ),
                  ),
                  if (_selectionMode && itemId != null)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleItemSelected(itemId),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: titleStr.trim().isEmpty
                          ? Text(
                              tx('بانەر #${b['id']}'),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            )
                          : Text(
                              tx(titleStr),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                    ),
                    _couponActiveBadge(active),
                    bannerActions,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bannerRowActions(Map<String, dynamic> b) {
    final active = b['is_active'] == true;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit_outlined, color: RegaColors.blue, size: 20),
          tooltip: tx('دەستکاریکردن'),
          onPressed: () => _showBannerDialog(existing: b),
        ),
        Switch(
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          value: active,
          onChanged: (v) async {
            await widget.api.updateBanner(b['id'] as int, {'is_active': v});
            _load();
          },
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline, color: RegaColors.crimson),
          onPressed: () async {
            await widget.api.deleteBanner(b['id'] as int);
            _load();
          },
        ),
      ],
    );
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) {
        _couponSelectedIds.clear();
        _bannerSelectedIds.clear();
        _notificationSelectedIds.clear();
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectionMode = false;
      _couponSelectedIds.clear();
      _bannerSelectedIds.clear();
      _notificationSelectedIds.clear();
    });
  }

  void _selectAllActive() {
    setState(() {
      switch (_marketingTab) {
        case 0:
          _couponSelectedIds
            ..clear()
            ..addAll(_couponIds);
        case 1:
          _bannerSelectedIds
            ..clear()
            ..addAll(_bannerIds);
        default:
          _notificationSelectedIds
            ..clear()
            ..addAll(_notificationIds);
      }
    });
  }

  void _toggleItemSelected(int id) {
    setState(() {
      final set = switch (_marketingTab) {
        0 => _couponSelectedIds,
        1 => _bannerSelectedIds,
        _ => _notificationSelectedIds,
      };
      if (set.contains(id)) {
        set.remove(id);
      } else {
        set.add(id);
      }
    });
  }

  Future<void> _bulkDeleteCoupons({required bool deleteAll}) async {
    final ids = deleteAll ? _couponIds : _couponSelectedIds.toList();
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
      deleteOne: widget.api.deleteCoupon,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _couponSelectedIds.clear();
    });
    _showSnack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _load();
  }

  Future<void> _bulkDeleteBanners({required bool deleteAll}) async {
    final ids = deleteAll ? _bannerIds : _bannerSelectedIds.toList();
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
      deleteOne: widget.api.deleteBanner,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _bannerSelectedIds.clear();
    });
    _showSnack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _load();
  }

  Future<void> _bulkDeleteNotifications({required bool deleteAll}) async {
    final ids = deleteAll ? _notificationIds : _notificationSelectedIds.toList();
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
      deleteOne: widget.api.deleteNotification,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _notificationSelectedIds.clear();
    });
    _showSnack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _load();
  }

  void _runBulkDeleteSelected() {
    switch (_marketingTab) {
      case 0:
        _bulkDeleteCoupons(deleteAll: false);
      case 1:
        _bulkDeleteBanners(deleteAll: false);
      default:
        _bulkDeleteNotifications(deleteAll: false);
    }
  }

  void _runBulkDeleteAll() {
    switch (_marketingTab) {
      case 0:
        _bulkDeleteCoupons(deleteAll: true);
      case 1:
        _bulkDeleteBanners(deleteAll: true);
      default:
        _bulkDeleteNotifications(deleteAll: true);
    }
  }

  void _showCouponDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(text: existing?['code']?.toString() ?? '');
    final titleCtrl = TextEditingController(text: existing?['title_ku']?.toString() ?? '');
    final valCtrl = TextEditingController(text: (existing?['discount_value'] ?? 2000).toString());
    final minCtrl = TextEditingController(text: (existing?['min_order_amount'] ?? 10000).toString());
    String type = existing?['discount_type']?.toString() ?? 'fixed';
    bool isActive = existing?['is_active'] ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
          actionsOverflowButtonSpacing: 8,
          title: Text(
            tx(isEdit ? 'دەستکاریکردنی کۆدی داشکاندن' : 'دروستکردنی کۆدی داشکاندنی نوێ (Coupon)'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SizedBox(
            width: AdminBreakpoints.dialogWidth(ctx, max: 480),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 500),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: codeCtrl,
                      decoration: InputDecoration(labelText: tx('کۆد (نمونە: KALAR50) *')),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(labelText: tx('ناونیشانی ئۆفەر (کوردی) *')),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: type,
                      decoration: InputDecoration(labelText: tx('جۆری داشکاندن')),
                      items: [
                        DropdownMenuItem(value: 'fixed', child: Text(tx('بڕی جێگیر بە دینار (Fixed IQD)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'percentage', child: Text(tx('ڕێژەی سەدی (%)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'free_delivery', child: Text(tx('گەیاندنی بێبەرامبەر (Free Delivery)'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setDialogState(() => type = v ?? 'fixed'),
                    ),
                    const SizedBox(height: 12),
                    ResponsiveFormRow(
                      breakpoint: 360,
                      first: TextField(
                        controller: valCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tx('بڕی داشکاندن')),
                      ),
                      second: TextField(
                        controller: minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tx('کەمترین بڕی داواکاری (د.ع)')),
                      ),
                    ),
                    if (isEdit) ...[
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: isActive,
                        onChanged: (v) => setDialogState(() => isActive = v),
                        title: Text(tx('چالاکە')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppStrings.tr('cancel', widget.lang))),
            ElevatedButton(
              onPressed: () async {
                if (codeCtrl.text.trim().isEmpty || titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final payload = {
                    'code': codeCtrl.text.trim(),
                    'title_ku': titleCtrl.text.trim(),
                    'discount_type': type,
                    'discount_value': int.tryParse(valCtrl.text) ?? 0,
                    'min_order_amount': int.tryParse(minCtrl.text) ?? 0,
                    'is_active': isActive,
                  };
                  if (isEdit) {
                    await widget.api.updateCoupon(existing['id'] as int, payload);
                    _showSnack('کۆدی داشکاندن نوێکرایەوە ✅');
                  } else {
                    await widget.api.createCoupon(payload);
                    _showSnack('کۆدی داشکاندن دروستکرا ✅');
                  }
                  _load();
                } catch (e) {
                  _showSnack(e.toString(), error: true);
                }
              },
              child: Text(AppStrings.tr('save', widget.lang)),
            ),
          ],
        ),
      ),
    );
  }

  void _showBannerDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final titleCtrl = TextEditingController(text: existing?['title_ku']?.toString() ?? '');
    final subCtrl = TextEditingController(text: existing?['subtitle_ku']?.toString() ?? '');
    final badgeCtrl = TextEditingController(text: existing?['badge_text']?.toString() ?? '');
    final imgCtrl = TextEditingController(text: existing?['image_url']?.toString() ?? '');
    bool isActive = existing?['is_active'] ?? true;
    bool uploadingImage = false;
    bool showUrlField = (existing?['image_url']?.toString() ?? '').trim().isNotEmpty;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewUrl = widget.api.resolveMediaUrl(imgCtrl.text.trim());
          return AlertDialog(
            insetPadding: AdminBreakpoints.dialogInset(ctx),
            contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
            actionsOverflowButtonSpacing: 8,
            title: Text(
              tx(isEdit ? 'دەستکاریکردنی بانەری ڕێکلام' : 'زیادکردنی بانەری نوێ بۆ ئەپی کڕیار'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            content: SizedBox(
              width: AdminBreakpoints.dialogWidth(ctx, max: 480),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 560),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AspectRatio(
                          aspectRatio: 16 / 7,
                          child: previewUrl.isEmpty
                              ? Container(
                                  color: RC.bg(const Color(0xFFF1F5F9)),
                                  alignment: Alignment.center,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.image_outlined, size: 36, color: RC.fg(Colors.grey)),
                                      const SizedBox(height: 6),
                                      Text(
                                        tx('پیشاندانی وێنەی ڕیکلام'),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: RC.fg(Colors.grey.shade600),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : Image.network(
                                  previewUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: RC.bg(const Color(0xFFF1F5F9)),
                                    alignment: Alignment.center,
                                    child: Icon(Icons.broken_image_outlined, color: RC.fg(Colors.grey)),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: uploadingImage
                            ? null
                            : () async {
                                final picked = await MediaPickService.pickImageForUpload();
                                if (picked == null) return;
                                setDialogState(() => uploadingImage = true);
                                try {
                                  final up = await widget.api.uploadMedia(picked.bytes, picked.name);
                                  final url = up['url']?.toString();
                                  if (url != null && url.isNotEmpty) {
                                    setDialogState(() {
                                      imgCtrl.text = url;
                                      showUrlField = true;
                                    });
                                    _showSnack(tx('وێنە بە سەرکەوتوویی بارکرا'));
                                  } else {
                                    _showSnack(AppStrings.tr('item_image_upload_failed', widget.lang), error: true);
                                  }
                                } catch (e) {
                                  _showSnack(e.toString(), error: true);
                                } finally {
                                  setDialogState(() => uploadingImage = false);
                                }
                              },
                        child: uploadingImage
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                tx(uploadingImage
                                    ? AppStrings.tr('item_image_uploading', widget.lang)
                                    : 'هەڵبژاردن و بارکردنی وێنەی ڕیکلام'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w900),
                              ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => setDialogState(() => showUrlField = !showUrlField),
                        child: Text(
                          tx(showUrlField ? 'شاردنەوەی بەستەری وێنە' : 'یان بەستەری وێنە دابنێ (URL)'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                      if (showUrlField) ...[
                        const SizedBox(height: 4),
                        TextField(
                          controller: imgCtrl,
                          onChanged: (_) => setDialogState(() {}),
                          decoration: InputDecoration(
                            labelText: tx('بەستەری وێنە (Image URL)'),
                            hintText: tx('دوای بارکردن خۆکار پڕدەبێتەوە'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: titleCtrl,
                        decoration: InputDecoration(
                          labelText: tx('سەردێڕ (ئارەزوومەندانە)'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: subCtrl,
                        decoration: InputDecoration(labelText: tx('ژێرنووس (ئارەزوومەندانە)')),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: badgeCtrl,
                        decoration: InputDecoration(labelText: tx('تاگی سەر بانەر (ئارەزوومەندانە)')),
                      ),
                      if (isEdit) ...[
                        const SizedBox(height: 10),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: isActive,
                          onChanged: (v) => setDialogState(() => isActive = v),
                          title: Text(tx('چالاکە')),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppStrings.tr('cancel', widget.lang)),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (imgCtrl.text.trim().isEmpty) {
                    _showSnack(tx('تکایە وێنەی ڕیکلام بار بکە'), error: true);
                    return;
                  }
                  Navigator.pop(ctx);
                  try {
                    final payload = {
                      'title_ku': titleCtrl.text.trim(),
                      'subtitle_ku': subCtrl.text.trim(),
                      'badge_text': badgeCtrl.text.trim().isEmpty ? null : badgeCtrl.text.trim(),
                      'image_url': imgCtrl.text.trim(),
                      'target_type': 'none',
                      'is_active': isActive,
                    };
                    if (isEdit) {
                      await widget.api.updateBanner(existing['id'] as int, payload);
                      _showSnack('بانەری ڕێکلام نوێکرایەوە ✅');
                    } else {
                      await widget.api.createBanner(payload);
                      _showSnack('بانەری نوێ زیادکرا ✅');
                    }
                    _load();
                  } catch (e) {
                    _showSnack(e.toString(), error: true);
                  }
                },
                child: Text(AppStrings.tr('save', widget.lang)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showBroadcastDialog() async {
    final ok = await showSendCustomerNotificationDialog(
      context,
      api: widget.api,
      lang: widget.lang,
    );
    if (ok) {
      _showSnack('ئاگاداری نێردرا — لە سندوقی ئەپی کڕیار دەردەکەوێت');
      _load();
    }
  }

  List<Map<String, dynamic>> get _customerNotifications {
    return _notifications
        .where((raw) {
          final n = raw as Map<String, dynamic>;
          final aud = n['target_audience']?.toString() ?? '';
          final type = n['type']?.toString() ?? '';
          if (type == 'order') return false;
          if (aud == 'customers' || aud == 'all') return true;
          if (aud == 'specific_user') {
            return n['campaign_id'] != null || type == 'general';
          }
          return false;
        })
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String _notificationAudienceLabel(Map<String, dynamic> n) {
    final aud = n['target_audience']?.toString() ?? 'customers';
    final recipients = (n['recipient_count'] as num?)?.toInt() ?? 1;
    if (aud == 'specific_user') return tx('کڕیاری هەڵبژێردراو ($recipients)');
    if (aud == 'all') return tx('هەموو بەکارهێنەران');
    return tx('هەموو کڕیاران ($recipients)');
  }

  Widget _buildNotificationMobileCard(Map<String, dynamic> n) {
    final surfaces = AdminSurfaces.of(context);
    final id = (n['id'] as num?)?.toInt();
    final selected = id != null && _notificationSelectedIds.contains(id);
    return Material(
      color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _selectionMode && id != null ? () => _toggleItemSelected(id) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (_selectionMode && id != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleItemSelected(id),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      tx(n['title_ku']?.toString() ?? ''),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                  ),
                  if (id != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, color: RegaColors.crimson),
                      onPressed: () async {
                        await widget.api.deleteNotification(id);
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tx(n['body_ku']?.toString() ?? ''),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: surfaces.textSecondary, height: 1.35),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _notifMetaChip(tx(n['tag']?.toString() ?? 'ئاگاداری')),
                  _notifMetaChip(_notificationAudienceLabel(n)),
                  if (n['discount_badge'] != null)
                    _notifMetaChip(tx(n['discount_badge']?.toString() ?? '')),
                  _notifMetaChip('#${n['id']}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notifMetaChip(String label) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: surfaces.chipFill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: surfaces.textSecondary),
      ),
    );
  }

  Widget _buildNotificationsTableCard(List<Map<String, dynamic>> list) {
    final surfaces = AdminSurfaces.of(context);
    Widget emptyState() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              tx('هیچ ئاگادارییەک نییە'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: RC.fg(const Color(0xFF94A3B8)),
              ),
            ),
          ),
        );

    return Container(
      decoration: surfaces.cardDecoration(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 820) {
            return Column(
              children: [
                if (list.isEmpty) emptyState() else ...list.map(_buildNotificationMobileCard),
              ],
            );
          }
          const tableWidth = 1050.0;
          return Scrollbar(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: tableWidth,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: surfaces.mutedFill,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                        border: Border(bottom: BorderSide(color: surfaces.hairline)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 52, child: Text(tx('ID'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          Expanded(flex: 3, child: Text(tx('سەردێڕ'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          Expanded(flex: 4, child: Text(tx('ناوەڕۆک'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          Expanded(flex: 2, child: Text(tx('ئامانج'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          SizedBox(width: 64, child: Text(tx('وەرگر'), textAlign: TextAlign.center, style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          SizedBox(width: 88, child: Text(tx('تاگ'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          SizedBox(width: 96, child: Text(tx('باج'), style: _tableHeaderStyle)),
                          const SizedBox(width: 8),
                          SizedBox(width: 48, child: Text('', textAlign: TextAlign.end, style: _tableHeaderStyle)),
                        ],
                      ),
                    ),
                    if (list.isEmpty)
                      emptyState()
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: surfaces.hairline),
                        itemBuilder: (context, index) {
                          final n = list[index];
                          final id = (n['id'] as num?)?.toInt();
                          final selected = id != null && _notificationSelectedIds.contains(id);
                          return Material(
                            color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
                            child: InkWell(
                              onTap: _selectionMode && id != null ? () => _toggleItemSelected(id) : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                                child: Row(
                                  children: [
                                    if (_selectionMode && id != null)
                                      Padding(
                                        padding: const EdgeInsetsDirectional.only(end: 8),
                                        child: BulkSelectBadge(
                                          selected: selected,
                                          onChanged: (_) => _toggleItemSelected(id),
                                        ),
                                      ),
                                    SizedBox(
                                      width: 52,
                                      child: Text(
                                        '#$id',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                          color: surfaces.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        tx(n['title_ku']?.toString() ?? ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 4,
                                      child: Text(
                                        tx(n['body_ku']?.toString() ?? ''),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary, height: 1.3),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        _notificationAudienceLabel(n),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 64,
                                      child: Text(
                                        '${n['recipient_count'] ?? 1}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 88,
                                      child: Text(
                                        tx(n['tag']?.toString() ?? '—'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 96,
                                      child: Text(
                                        tx(n['discount_badge']?.toString() ?? '—'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 48,
                                      child: id == null
                                          ? null
                                          : IconButton(
                                              visualDensity: VisualDensity.compact,
                                              icon: const Icon(Icons.delete_outline, color: RegaColors.crimson),
                                              onPressed: () async {
                                                await widget.api.deleteNotification(id);
                                                _load();
                                              },
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNotificationsPanel() {
    final customerNotifs = _customerNotifications;
    final pad = AdminBreakpoints.pagePadH(context);
    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ElevatedButton(
            onPressed: _showBroadcastDialog,
            child: Text(tx('ناردنی ئاگاداری نوێ')),
          ),
        ),
        const SizedBox(height: 14),
        _buildNotificationsTableCard(customerNotifs),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = AdminBreakpoints.pagePadH(context);
    final surfaces = AdminSurfaces.of(context);
    final customerNotifCount = _customerNotifications.length;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, pad < 16 ? 10 : 18, pad, 6),
          child: _buildMarketingTopHeader(),
        ),
        if (!_notificationsOnly && _tabCtrl != null)
          Material(
            color: surfaces.elevated,
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              labelPadding: const EdgeInsets.symmetric(horizontal: 14),
              indicatorColor: RegaColors.orange,
              labelColor: RegaColors.orange,
              unselectedLabelColor: surfaces.textSecondary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              dividerColor: surfaces.hairline,
              tabs: [
                Tab(text: tx('کۆدەکانی داشکاندن (${_coupons.length})')),
                Tab(text: tx('بانەرەکان (${_banners.length})')),
                Tab(text: tx('ئاگادارکردنەوەکان ($customerNotifCount)')),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorRetryView(message: _error!, onRetry: _load)
                  : _notificationsOnly
                      ? _buildNotificationsPanel()
                      : TabBarView(
                          controller: _tabCtrl,
                          children: [
                            _buildCouponsTab(),
                            _buildBannersTab(),
                            _buildNotificationsPanel(),
                          ],
                        ),
        ),
      ],
    );
  }
}

