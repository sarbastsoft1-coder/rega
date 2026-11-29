part of '../support_settings_screen.dart';

mixin _SupportSettingsScreenUiHeader on _SupportSettingsScreenStateAccess {
  // ============================================================================
  // 1. TOP HEADER (Matching Screenshot)
  // ============================================================================
  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;

        final phone = constraints.maxWidth < AdminBreakpoints.phone;
        final title = Text(
          tx('ڕێکخستنەکان'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: phone ? 18 : 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: AdminSurfaces.of(context).textPrimary,
          ),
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
    const tabs = [
      'گشتی',
      'هەژمار',
      'ئاگادارکردنەوە',
      'پارەدان',
      'ئاسایش',
      'بەشەکانی ئەپ',
      'ئاگاداری کڕیار',
      'کۆپۆن و ڕیکلام',
    ];

    final surfaces = AdminSurfaces.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: surfaces.hairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: List.generate(tabs.length, (idx) {
            final isSelected = _s._selectedSubTab == idx;
            return InkWell(
              onTap: () => setState(() => _s._selectedSubTab = idx),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.symmetric(horizontal: isPhone ? 12 : 16, vertical: 10),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected ? RegaColors.orange : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  tx(tabs[idx]),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? RegaColors.orange : surfaces.textSecondary,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
