part of '../support_settings_screen.dart';

mixin _SupportSettingsScreenUiHeader on _SupportSettingsScreenStateAccess {
  // ============================================================================
  // 1. TOP HEADER (Matching Screenshot)
  // ============================================================================
  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;

        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tx('ڕێکخستنەکان'),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: RC.fg(Color(0xFF111827)),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              tx('بەڕێوەبردنی هەژمار و خزمەتگوزارییەکانی REGA'),
              style: TextStyle(
                fontSize: 12.5,
                color: RC.fg(Color(0xFF6B7280)),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _s._searchCtrl,
          hintText: tx('...گەڕان لە ناو سیستەمدا'),
          onGoToSettings: () => setState(() => _s._selectedSubTab = 1),
        );

        if (constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topActions,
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
              topActions,
            ],
          );
        } else {
          return Row(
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
  // 2. SUB-NAVIGATION TABS (Matching Screenshot)
  // ============================================================================
  Widget _buildSubTabsRow() {
    final isPhone = MediaQuery.sizeOf(context).width < AdminBreakpoints.phone;
    final tabs = [
      {'name': 'گشتی', 'icon': Icons.tune_rounded},
      {'name': 'هەژمار', 'icon': Icons.person_outline_rounded},
      {'name': 'ئاگادارکردنەوە', 'icon': Icons.notifications_none_rounded},
      {'name': 'پارەدان', 'icon': Icons.payments_outlined},
      {'name': 'ئاسایش', 'icon': Icons.shield_outlined},
      {'name': 'بەشەکانی ئەپ', 'icon': Icons.grid_view_rounded},
      {'name': 'ئاگاداری کڕیار', 'icon': Icons.notifications_active_rounded},
      {'name': 'کۆپۆن و ڕیکلام', 'icon': Icons.campaign_rounded},
    ];

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: RC.bg(Color(0xFFE2E8F0)), width: 1.5)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: List.generate(tabs.length, (idx) {
            final isSelected = _s._selectedSubTab == idx;
            final tab = tabs[idx];
            return InkWell(
              onTap: () => setState(() => _s._selectedSubTab = idx),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.symmetric(horizontal: isPhone ? 14 : 22, vertical: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected ? RC.bg(Color(0xFFEA580C)) : Colors.transparent,
                      width: 2.8,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab['icon'] as IconData,
                      size: 17,
                      color: isSelected ? RC.fg(Color(0xFFEA580C)) : RC.bg(Color(0xFF64748B)),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      tx(tab['name'] as String),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                        color: isSelected ? RC.bg(Color(0xFFEA580C)) : RC.bg(Color(0xFF64748B)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
