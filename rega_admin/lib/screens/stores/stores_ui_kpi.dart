part of '../stores_screen.dart';

mixin _StoresScreenUiKpi on _StoresScreenStateAccess {
  // ============================================================================
  // 2. 4 TOP KPI METRIC SUMMARY CARDS — 2×2 on phone, 4 across on desktop
  // ============================================================================
  Widget _buildKPICardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Scroll views can report infinite maxWidth — fall back to viewport.
        final pad = AdminBreakpoints.pagePadH(context);
        final screenW = MediaQuery.sizeOf(context).width;
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : (screenW - pad * 2).clamp(280.0, screenW);

        final gap = adminKpiGap(width);
        final cols = adminKpiCols(width);
        final cardW = AdminBreakpoints.cardWidth(width, cols, gap);
        final compact = cols == 2;

        Widget cell({
          required String title,
          required String value,
          required IconData icon,
          required Color iconBg,
          required Color iconColor,
        }) {
          return SizedBox(
            width: cardW,
            child: _buildKPICard(
              title: title,
              value: value,
              icon: icon,
              iconBg: iconBg,
              iconColor: iconColor,
              compact: compact,
            ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            cell(
              title: AppStrings.tr('kpi_total_vendors', widget.lang),
              value: _s._d(_s._registeredVendors),
              icon: Icons.groups_rounded,
              iconBg: RC.bg(Color(0xFFDCFCE7)),
              iconColor: RC.fg(Color(0xFF16A34A)),
            ),
            cell(
              title: AppStrings.tr('kpi_active_vendors', widget.lang),
              value: _s._d(_s._activeVendors),
              icon: Icons.person_outline_rounded,
              iconBg: RC.bg(Color(0xFFDCFCE7)),
              iconColor: RC.fg(Color(0xFF16A34A)),
            ),
            cell(
              title: AppStrings.tr('kpi_pending_approval', widget.lang),
              value: _s._d(_s._pendingApproval),
              icon: Icons.access_time_rounded,
              iconBg: RC.bg(Color(0xFFFEF3C7)),
              iconColor: RC.fg(Color(0xFFD97706)),
            ),
            cell(
              title: AppStrings.tr('kpi_today_orders', widget.lang),
              value: _s._d(_s._todayOrders),
              icon: Icons.description_outlined,
              iconBg: RC.bg(Color(0xFFFFEDD5)),
              iconColor: RC.fg(Color(0xFFEA580C)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildKPICard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    bool compact = false,
  }) {
    return AdminKpiTile(
      title: title,
      value: value,
      icon: icon,
      iconBg: iconBg,
      iconColor: iconColor,
    );
  }
}
