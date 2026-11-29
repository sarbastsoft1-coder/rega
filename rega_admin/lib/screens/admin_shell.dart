import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../state/admin_app_notifier.dart';
import '../state/admin_domain_notifiers.dart';
import '../widgets/admin_top_header.dart';
import 'customer_part_screen.dart';
import 'dashboard_screen.dart';
import 'delivery_part_screen.dart';
import 'drivers_screen.dart';
import 'accounting_screen.dart';
import 'order_intake_screen.dart';
import 'orders_screen.dart';
import 'service_areas_part_screen.dart';
import 'stores_screen.dart';
import 'products_screen.dart';
import 'admin_staff_screen.dart';
import 'support_settings_screen.dart';
import 'vendor_part_screen.dart';

import '../rega_i18n.dart';

/// Hub overlays that reuse existing hub screens without new routes.
enum _HubOverlay { none, vendor, delivery }

class AdminShell extends StatefulWidget {
  final ApiClient api;
  final Map<String, dynamic> currentUser;
  final String lang;
  final bool isDark;
  final ValueChanged<String> onLangChanged;
  final ValueChanged<bool> onThemeChanged;
  final VoidCallback onLogout;
  final int initialIndex;
  final ValueChanged<int>? onTabChanged;

  const AdminShell({
    super.key,
    required this.api,
    required this.currentUser,
    required this.lang,
    required this.isDark,
    required this.onLangChanged,
    required this.onThemeChanged,
    required this.onLogout,
    this.initialIndex = 0,
    this.onTabChanged,
  });

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  late int _selectedIndex;
  int _pendingOrdersBadge = 0;
  int _onlineStoresBadge = 0;
  int _onlineDriversBadge = 0;
  int _openTicketsBadge = 0;
  /// Bumped on manual refresh so the active screen remounts and reloads live API data.
  int _dataRefreshKey = 0;
  bool _refreshing = false;

  /// User's explicit sidebar choice on laptop/desktop. `null` = automatic
  /// (icon rail below [AdminBreakpoints.laptop], full sidebar above it).
  bool? _sidebarCollapsedPref;

  /// Vendor / Delivery hub screens stay reachable without new routes.
  _HubOverlay _hubOverlay = _HubOverlay.none;

  /// Expanded state for collapsible nav groups (keyed by group id).
  late Set<String> _expandedGroups;

  bool _isSidebarCollapsed(double screenWidth) =>
      _sidebarCollapsedPref ?? screenWidth < AdminBreakpoints.laptop;

  @override
  void initState() {
    super.initState();
    final maxTab = AdminNavNotifier.tabPaths.length - 1;
    _selectedIndex = widget.initialIndex.clamp(0, maxTab);
    final tabParam = Uri.base.queryParameters['tab'];
    if (tabParam != null) {
      final idx = int.tryParse(tabParam);
      if (idx != null && idx >= 0 && idx <= maxTab) {
        _selectedIndex = idx;
      }
    }
    _expandedGroups = {
      'orders',
      'customers',
      'vendors',
      'drivers',
      'products',
      'finance',
      'system',
    };
    _expandGroupForIndex(_selectedIndex);
    _refreshBadges();
  }

  @override
  void didUpdateWidget(covariant AdminShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex &&
        _selectedIndex != widget.initialIndex) {
      setState(() {
        _selectedIndex = widget.initialIndex.clamp(0, AdminNavNotifier.tabPaths.length - 1);
        _hubOverlay = _HubOverlay.none;
        _expandGroupForIndex(_selectedIndex);
      });
    }
  }

  void _expandGroupForIndex(int idx) {
    final groupId = _groupIdForTab(idx);
    if (groupId != null) _expandedGroups.add(groupId);
  }

  String? _groupIdForTab(int idx) {
    switch (idx) {
      case 1:
      case 2:
        return 'orders';
      case 4:
        return 'customers';
      case 6:
        return 'vendors';
      case 3:
        return 'drivers';
      case 7:
        return 'products';
      case 8:
        return 'finance';
      case 5:
      case 9:
      case 10:
        return 'system';
      default:
        return null;
    }
  }

  void _selectTab(int idx) {
    setState(() {
      _selectedIndex = idx;
      _hubOverlay = _HubOverlay.none;
      _expandGroupForIndex(idx);
    });
    widget.onTabChanged?.call(idx);
  }

  void _openHub(_HubOverlay hub) {
    setState(() {
      _hubOverlay = hub;
      if (hub == _HubOverlay.vendor) {
        _expandedGroups.add('vendors');
      } else if (hub == _HubOverlay.delivery) {
        _expandedGroups.add('drivers');
      }
    });
  }

  void _toggleGroup(String groupId) {
    setState(() {
      if (_expandedGroups.contains(groupId)) {
        _expandedGroups.remove(groupId);
      } else {
        _expandedGroups.add(groupId);
      }
    });
  }

  Future<void> _refreshBadges() async {
    try {
      final dash = context.read<DashboardNotifier>();
      final inbox = context.read<AdminInboxNotifier>();
      await Future.wait([
        dash.load(days: 7, silent: true),
        inbox.load(silent: true),
      ]);
      if (mounted) {
        setState(() {
          _pendingOrdersBadge = dash.pendingOrders;
          _onlineStoresBadge = dash.onlineStores;
          _onlineDriversBadge = dash.onlineDrivers;
          _openTicketsBadge = dash.openTickets;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshAllLiveData() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await Future.wait([
        _refreshBadges(),
        context.read<OrdersNotifier>().load(silent: true),
        context.read<DriversNotifier>().load(silent: true),
        context.read<CustomersNotifier>().load(silent: true),
        context.read<StoresNotifier>().load(silent: true),
        context.read<AdminInboxNotifier>().load(silent: true),
      ]);
      if (!mounted) return;
      setState(() => _dataRefreshKey++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.tr('refresh', widget.lang)),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  List<_NavLeaf> _railLeaves() => [
        _NavLeaf.tab(0, Icons.dashboard_outlined, AppStrings.tr('nav_dashboard', widget.lang)),
        _NavLeaf.tab(1, Icons.headset_mic_outlined, AppStrings.tr('nav_order_intake', widget.lang)),
        _NavLeaf.tab(2, Icons.receipt_long_outlined, AppStrings.tr('nav_orders', widget.lang)),
        _NavLeaf.tab(4, Icons.hub_outlined, AppStrings.tr('nav_customer_hub', widget.lang)),
        _NavLeaf.hub(_HubOverlay.vendor, Icons.storefront_outlined, AppStrings.tr('nav_vendor_hub', widget.lang)),
        _NavLeaf.tab(6, Icons.store_outlined, AppStrings.tr('nav_stores', widget.lang)),
        _NavLeaf.hub(_HubOverlay.delivery, Icons.local_shipping_outlined, AppStrings.tr('nav_delivery_hub', widget.lang)),
        _NavLeaf.tab(3, Icons.two_wheeler_outlined, AppStrings.tr('nav_drivers', widget.lang)),
        _NavLeaf.tab(7, Icons.restaurant_menu_outlined, AppStrings.tr('nav_vendor_items', widget.lang)),
        _NavLeaf.tab(8, Icons.account_balance_wallet_outlined, AppStrings.tr('nav_finance', widget.lang)),
        _NavLeaf.tab(5, Icons.map_outlined, AppStrings.tr('nav_service_cities', widget.lang)),
        _NavLeaf.tab(9, Icons.admin_panel_settings_outlined, AppStrings.tr('nav_staff', widget.lang)),
        _NavLeaf.tab(10, Icons.settings_outlined, AppStrings.tr('nav_support', widget.lang)),
      ];

  List<_NavSection> _buildNavSections() {
    final lang = widget.lang;
    return [
      _NavSection.single(
        _NavLeaf.tab(0, Icons.dashboard_outlined, AppStrings.tr('nav_dashboard', lang)),
      ),
      _NavSection.group(
        id: 'orders',
        title: AppStrings.tr('nav_group_orders', lang),
        children: [
          _NavLeaf.tab(1, Icons.headset_mic_outlined, AppStrings.tr('nav_order_intake', lang)),
          _NavLeaf.tab(2, Icons.receipt_long_outlined, AppStrings.tr('nav_orders', lang)),
        ],
      ),
      _NavSection.group(
        id: 'customers',
        title: AppStrings.tr('nav_group_customers', lang),
        children: [
          _NavLeaf.tab(4, Icons.hub_outlined, AppStrings.tr('nav_customer_hub', lang)),
        ],
      ),
      _NavSection.group(
        id: 'vendors',
        title: AppStrings.tr('nav_group_vendors', lang),
        children: [
          _NavLeaf.hub(_HubOverlay.vendor, Icons.storefront_outlined, AppStrings.tr('nav_vendor_hub', lang)),
          _NavLeaf.tab(6, Icons.store_outlined, AppStrings.tr('nav_stores', lang)),
        ],
      ),
      _NavSection.group(
        id: 'drivers',
        title: AppStrings.tr('nav_group_drivers', lang),
        children: [
          _NavLeaf.hub(_HubOverlay.delivery, Icons.local_shipping_outlined, AppStrings.tr('nav_delivery_hub', lang)),
          _NavLeaf.tab(3, Icons.two_wheeler_outlined, AppStrings.tr('nav_drivers', lang)),
        ],
      ),
      _NavSection.group(
        id: 'products',
        title: AppStrings.tr('nav_group_products', lang),
        children: [
          _NavLeaf.tab(7, Icons.restaurant_menu_outlined, AppStrings.tr('nav_vendor_items', lang)),
        ],
      ),
      _NavSection.group(
        id: 'finance',
        title: AppStrings.tr('nav_group_finance', lang),
        children: [
          _NavLeaf.tab(8, Icons.account_balance_wallet_outlined, AppStrings.tr('nav_finance', lang)),
        ],
      ),
      _NavSection.group(
        id: 'system',
        title: AppStrings.tr('nav_group_system', lang),
        children: [
          _NavLeaf.tab(5, Icons.map_outlined, AppStrings.tr('nav_service_cities', lang)),
          _NavLeaf.tab(9, Icons.admin_panel_settings_outlined, AppStrings.tr('nav_staff', lang)),
          _NavLeaf.tab(10, Icons.settings_outlined, AppStrings.tr('nav_support', lang)),
        ],
      ),
    ];
  }

  bool _isLeafActive(_NavLeaf leaf) {
    if (leaf.hub != null) return _hubOverlay == leaf.hub;
    if (leaf.tabIndex == null) return false;
    return _hubOverlay == _HubOverlay.none && _selectedIndex == leaf.tabIndex;
  }

  int _badgeForLeaf(_NavLeaf leaf) {
    if (leaf.hub != null) return 0;
    switch (leaf.tabIndex) {
      case 1:
      case 2:
        return _pendingOrdersBadge;
      case 3:
        return _onlineDriversBadge;
      case 6:
        return _onlineStoresBadge;
      case 10:
        return _openTicketsBadge;
      default:
        return 0;
    }
  }

  String _activePageTitle() {
    if (_hubOverlay == _HubOverlay.vendor) {
      return AppStrings.tr('nav_vendor_hub', widget.lang);
    }
    if (_hubOverlay == _HubOverlay.delivery) {
      return AppStrings.tr('nav_delivery_hub', widget.lang);
    }
    for (final leaf in _railLeaves()) {
      if (leaf.tabIndex == _selectedIndex) return leaf.label;
    }
    return AppStrings.tr('nav_dashboard', widget.lang);
  }

  void _activateLeaf(_NavLeaf leaf, {required bool isDrawer, required BuildContext ctx}) {
    if (leaf.hub != null) {
      _openHub(leaf.hub!);
    } else if (leaf.tabIndex != null) {
      _selectTab(leaf.tabIndex!);
    }
    if (isDrawer) Navigator.pop(ctx);
  }

  String _formatBadge(int count) {
    if (count <= 0) return '';
    if (count > 99) return '99+';
    return '$count';
  }

  Widget _buildActiveScreen() {
    final key = ValueKey('admin-tab-$_selectedIndex-$_hubOverlay-$_dataRefreshKey');
    if (_hubOverlay == _HubOverlay.vendor) {
      return VendorPartScreen(
        key: key,
        api: widget.api,
        lang: widget.lang,
        onDataChanged: _refreshBadges,
      );
    }
    if (_hubOverlay == _HubOverlay.delivery) {
      return DeliveryPartScreen(
        key: key,
        api: widget.api,
        lang: widget.lang,
        onDataChanged: _refreshBadges,
      );
    }
    switch (_selectedIndex) {
      case 0:
        return DashboardScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onNavigateTab: _selectTab,
        );
      case 1:
        return OrderIntakeScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onChanged: _refreshBadges,
        );
      case 2:
        return OrdersScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onOrderChanged: _refreshBadges,
        );
      case 3:
        return DriversScreen(key: key, api: widget.api, lang: widget.lang);
      case 4:
        return CustomerPartScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onDataChanged: _refreshBadges,
        );
      case 5:
        return ServiceAreasPartScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
        );
      case 6:
        return StoresScreen(key: key, api: widget.api, lang: widget.lang);
      case 7:
        return ProductsScreen(key: key, api: widget.api, lang: widget.lang);
      case 8:
        return AccountingScreen(key: key, api: widget.api, lang: widget.lang);
      case 9:
        return AdminStaffScreen(key: key, api: widget.api, lang: widget.lang);
      case 10:
        return SupportSettingsScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onChanged: _refreshBadges,
        );
      default:
        return OrderIntakeScreen(
          key: key,
          api: widget.api,
          lang: widget.lang,
          onChanged: _refreshBadges,
        );
    }
  }

  Widget _buildSidebar({required bool isDrawer, bool collapsed = false}) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final rail = collapsed && !isDrawer;
    final double width = rail
        ? AdminBreakpoints.sidebarRail
        : (!isDrawer && screenWidth >= AdminBreakpoints.wide
            ? AdminBreakpoints.sidebarWide
            : AdminBreakpoints.sidebarNormal);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: width,
      decoration: const BoxDecoration(
        color: RegaColors.sidebarBg,
        border: BorderDirectional(
          end: BorderSide(color: RegaColors.sidebarDivider, width: 1),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            _buildSidebarBrand(rail: rail),
            Expanded(
              child: rail
                  ? _buildRailNav(isDrawer: isDrawer)
                  : _buildGroupedNav(isDrawer: isDrawer),
            ),
            _buildSidebarFooter(rail: rail),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarBrand({required bool rail}) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        rail ? 12 : 16,
        rail ? 16 : 18,
        rail ? 12 : 16,
        rail ? 12 : 14,
      ),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: RegaColors.sidebarDivider, width: 1),
        ),
      ),
      child: rail
          ? Center(
              child: _SidebarLogoMark(size: 34),
            )
          : Row(
              children: [
                const _SidebarLogoMark(size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tx('REGA'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'NotoKufiArabic',
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      letterSpacing: 1.6,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSidebarFooter({required bool rail}) {
    final logoutLabel = AppStrings.tr('logout', widget.lang);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(rail ? 10 : 12, 10, rail ? 10 : 12, 14),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: RegaColors.sidebarDivider, width: 1),
        ),
      ),
      child: rail
          ? Tooltip(
              message: logoutLabel,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.onLogout,
                  hoverColor: RegaColors.sidebarHover,
                  child: const SizedBox(
                    height: 40,
                    child: Icon(
                      Icons.logout_rounded,
                      size: 19,
                      color: Color(0xB3FFFFFF),
                    ),
                  ),
                ),
              ),
            )
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onLogout,
                hoverColor: RegaColors.sidebarHover,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.logout_rounded,
                        size: 18,
                        color: Color(0xB3FFFFFF),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          logoutLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'NotoKufiArabic',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xB3FFFFFF),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildRailNav({required bool isDrawer}) {
    final leaves = _railLeaves();
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemCount: leaves.length,
      itemBuilder: (ctx, i) {
        final leaf = leaves[i];
        final active = _isLeafActive(leaf);
        final badge = _badgeForLeaf(leaf);
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Tooltip(
            message: leaf.label,
            preferBelow: false,
            child: Material(
              color: active ? RegaColors.sidebarActiveSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                hoverColor: RegaColors.sidebarHover,
                onTap: () => _activateLeaf(leaf, isDrawer: isDrawer, ctx: ctx),
                child: SizedBox(
                  height: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (active)
                        const PositionedDirectional(
                          start: 0,
                          top: 10,
                          bottom: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: RegaColors.orange,
                              borderRadius: BorderRadiusDirectional.horizontal(
                                end: Radius.circular(3),
                              ),
                            ),
                            child: SizedBox(width: 3),
                          ),
                        ),
                      Icon(
                        leaf.icon,
                        size: 20,
                        color: active
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.68),
                      ),
                      if (badge > 0)
                        PositionedDirectional(
                          top: 6,
                          end: 8,
                          child: _NavBadgeChip(count: badge, compact: true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGroupedNav({required bool isDrawer}) {
    final sections = _buildNavSections();
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      children: [
        for (final section in sections) ...[
          if (section.isSingle)
            _buildNavLeafTile(section.single!, isDrawer: isDrawer, indent: false)
          else ...[
            _buildGroupHeader(section),
            if (_expandedGroups.contains(section.id))
              for (final child in section.children)
                _buildNavLeafTile(child, isDrawer: isDrawer, indent: true),
          ],
          const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _buildGroupHeader(_NavSection section) {
    final expanded = _expandedGroups.contains(section.id);
    final hasActiveChild = section.children.any(_isLeafActive);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: RegaColors.sidebarHover,
          onTap: () => _toggleGroup(section.id!),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    section.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'NotoKufiArabic',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      height: 1.2,
                      color: hasActiveChild
                          ? Colors.white.withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.48),
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 16,
                    color: Colors.white.withValues(alpha: 0.40),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavLeafTile(
    _NavLeaf leaf, {
    required bool isDrawer,
    required bool indent,
  }) {
    final active = _isLeafActive(leaf);
    final badge = _badgeForLeaf(leaf);
    final badgeText = _formatBadge(badge);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: 2,
        start: indent ? 2 : 0,
      ),
      child: Material(
        color: active ? RegaColors.sidebarActiveSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: RegaColors.sidebarHover,
          onTap: () => _activateLeaf(leaf, isDrawer: isDrawer, ctx: context),
          child: Stack(
            children: [
              if (active)
                const PositionedDirectional(
                  start: 0,
                  top: 8,
                  bottom: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: RegaColors.orange,
                      borderRadius: BorderRadiusDirectional.horizontal(
                        end: Radius.circular(3),
                      ),
                    ),
                    child: SizedBox(width: 3),
                  ),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  indent ? 12 : 10,
                  9,
                  10,
                  9,
                ),
                child: Row(
                  children: [
                    Icon(
                      leaf.icon,
                      size: 18,
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.70),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        leaf.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'NotoKufiArabic',
                          fontSize: 13,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                          color: active
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                    if (badgeText.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _NavBadgeChip(count: badge),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    // Phone / iPad portrait use drawer; wide tablets & desktop keep fixed sidebar.
    final isDesktop = screenWidth >= AdminBreakpoints.tablet;
    final sidebarCollapsed = _isSidebarCollapsed(screenWidth);
    final surfaces = AdminSurfaces.of(context);
    final surfaceColor = surfaces.elevated;

    final isPhone = screenWidth < AdminBreakpoints.phone;
    final isTightPhone = screenWidth < 380;

    return Scaffold(
      backgroundColor: surfaces.canvas,
      drawer: isDesktop
          ? null
          : Drawer(
              width: math.min(280.0, screenWidth * 0.84),
              child: _buildSidebar(isDrawer: true),
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (isDesktop)
              _buildSidebar(isDrawer: false, collapsed: sidebarCollapsed),
            Expanded(
              child: Column(
                children: [
                  // Sticky chrome: page title + language + theme + refresh.
                  Container(
                    height: isPhone ? 48 : 52,
                    padding: EdgeInsets.symmetric(
                      horizontal: isPhone ? 6 : 12,
                    ),
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      border: Border(
                        bottom: BorderSide(color: surfaces.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (isDesktop)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                            tooltip: AppStrings.tr(
                              sidebarCollapsed ? 'expand_menu' : 'collapse_menu',
                              widget.lang,
                            ),
                            icon: Icon(
                              sidebarCollapsed ? Icons.menu_rounded : Icons.menu_open_rounded,
                              size: 22,
                              color: surfaces.textSecondary,
                            ),
                            onPressed: () => setState(
                              () => _sidebarCollapsedPref = !sidebarCollapsed,
                            ),
                          ),
                        if (!isDesktop)
                          Builder(
                            builder: (ctx) => IconButton(
                              visualDensity: isPhone
                                  ? VisualDensity.compact
                                  : VisualDensity.standard,
                              padding: EdgeInsets.zero,
                              constraints: BoxConstraints(
                                minWidth: isTightPhone ? 36 : 40,
                                minHeight: 40,
                              ),
                              icon: Icon(
                                Icons.menu_rounded,
                                color: surfaces.textSecondary,
                              ),
                              onPressed: () => Scaffold.of(ctx).openDrawer(),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            _activePageTitle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'NotoKufiArabic',
                              fontWeight: FontWeight.w800,
                              fontSize: isPhone ? 13 : 15,
                              color: surfaces.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const AdminLocaleToggle(),
                        const SizedBox(width: 4),
                        const AdminThemeToggle(),
                        IconButton(
                          visualDensity: isPhone
                              ? VisualDensity.compact
                              : VisualDensity.standard,
                          padding: EdgeInsets.zero,
                          constraints: BoxConstraints(
                            minWidth: isTightPhone ? 36 : 40,
                            minHeight: 40,
                          ),
                          tooltip: AppStrings.tr('refresh', widget.lang),
                          onPressed: _refreshing ? null : _refreshAllLiveData,
                          icon: _refreshing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(
                                  Icons.sync_rounded,
                                  size: 20,
                                  color: surfaces.textSecondary,
                                ),
                        ),
                      ],
                    ),
                  ),
                  // Cap page width on 1920px+ monitors so tables/forms stay readable.
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AdminBreakpoints.contentMaxWidth,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: _buildActiveScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavLeaf {
  final int? tabIndex;
  final _HubOverlay? hub;
  final IconData icon;
  final String label;

  const _NavLeaf._({
    this.tabIndex,
    this.hub,
    required this.icon,
    required this.label,
  });

  factory _NavLeaf.tab(int index, IconData icon, String label) =>
      _NavLeaf._(tabIndex: index, icon: icon, label: label);

  factory _NavLeaf.hub(_HubOverlay hub, IconData icon, String label) =>
      _NavLeaf._(hub: hub, icon: icon, label: label);
}

class _NavSection {
  final String? id;
  final String? title;
  final _NavLeaf? single;
  final List<_NavLeaf> children;

  const _NavSection._({
    this.id,
    this.title,
    this.single,
    this.children = const [],
  });

  factory _NavSection.single(_NavLeaf leaf) => _NavSection._(single: leaf);

  factory _NavSection.group({
    required String id,
    required String title,
    required List<_NavLeaf> children,
  }) =>
      _NavSection._(id: id, title: title, children: children);

  bool get isSingle => single != null;
}

class _SidebarLogoMark extends StatelessWidget {
  final double size;

  const _SidebarLogoMark({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: RegaColors.sidebarCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: RegaColors.sidebarDivider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Image.asset(
          'assets/logo.png',
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => const Icon(
            Icons.local_shipping_rounded,
            size: 18,
            color: RegaColors.orange,
          ),
        ),
      ),
    );
  }
}

class _NavBadgeChip extends StatelessWidget {
  final int count;
  final bool compact;

  const _NavBadgeChip({
    required this.count,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final label = count > 99 ? '99+' : '$count';
    if (compact) {
      return Container(
        constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: RegaColors.orange,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'NotoKufiArabic',
              color: Colors.white,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: RegaColors.orange,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'NotoKufiArabic',
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          height: 1.15,
        ),
      ),
    );
  }
}
