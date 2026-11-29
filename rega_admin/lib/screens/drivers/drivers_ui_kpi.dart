part of '../drivers_screen.dart';

mixin _DriversScreenUiKpi on _DriversScreenStateAccess {
  // ============================================================================
  // 2. Top 4 Metric KPI Summary Cards (Matching Screenshot)
  // ============================================================================
  Widget _buildKpiSummaryRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = adminKpiGap(width);
        final cols = adminKpiCols(width);
        final cardWidth = AdminBreakpoints.cardWidth(width, cols, gap);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            // Card 1: کۆی ماتۆرسواران (Rightmost)
            SizedBox(
              width: cardWidth,
              child: _buildMetricCard(
                title: AppStrings.tr('kpi_total_couriers', widget.lang),
                value: _s._totalDriversKPI,
                icon: Icons.groups_rounded,
                iconBg: RC.bg(Color(0xFFF1F5F9)),
                iconColor: RC.fg(Color(0xFF475569)),
              ),
            ),
            // Card 2: چالاک
            SizedBox(
              width: cardWidth,
              child: _buildMetricCard(
                title: AppStrings.tr('active', widget.lang),
                value: _s._activeDriversKPI,
                icon: Icons.circle,
                iconBg: RC.bg(Color(0xFFDCFCE7)),
                iconColor: RC.fg(Color(0xFF16A34A)),
              ),
            ),
            // Card 3: لە دلیڤەری
            SizedBox(
              width: cardWidth,
              child: _buildMetricCard(
                title: AppStrings.tr('kpi_in_delivery', widget.lang),
                value: _s._inDeliveryKPI,
                icon: Icons.two_wheeler_rounded,
                iconBg: RC.bg(Color(0xFFEFF6FF)),
                iconColor: RC.fg(Color(0xFF2563EB)),
              ),
            ),
            // Card 4: چاوەڕوانی پەسەندکردن (Leftmost)
            SizedBox(
              width: cardWidth,
              child: _buildMetricCard(
                title: AppStrings.tr('kpi_pending_approval', widget.lang),
                value: _s._pendingApprovalKPI,
                icon: Icons.access_time_rounded,
                iconBg: RC.bg(Color(0xFFFEF3C7)),
                iconColor: RC.fg(Color(0xFFD97706)),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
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
