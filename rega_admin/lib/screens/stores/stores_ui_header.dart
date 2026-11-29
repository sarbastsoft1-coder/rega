part of '../stores_screen.dart';

mixin _StoresScreenUiHeader on _StoresScreenStateAccess {
  // ============================================================================
  // 1. TOP HEADER (Matching Screenshot)
  // ============================================================================
  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isCompact = w < AdminBreakpoints.headerCompact;
        final isNarrow = w < 960;
        final titleSize = w < 400 ? 18.0 : 22.0;

        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.tr('stores_title', widget.lang),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: titleSize,
                fontWeight: FontWeight.w900,
                color: AdminSurfaces.of(context).textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              AppStrings.tr('stores_subtitle', widget.lang),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: w < 400 ? 11.5 : 12.5,
                color: AdminSurfaces.of(context).textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );

        final addBtn = ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: RC.bg(Color(0xFFEA580C)),
            foregroundColor: RC.fg(Colors.white),
            elevation: 0,
            minimumSize: Size(isCompact ? double.infinity : 0, 44),
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 14 : 18, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            shadowColor: RC.bg(Color(0xFFEA580C)).withValues(alpha: 0.3),
          ),
          onPressed: _s._bulkBusy ? null : () => _s._showAddVendorDialog(),
          icon: Icon(Icons.add_rounded, size: 20, color: RC.fg(Colors.white)),
          label: Text(
            AppStrings.tr('add_vendor', widget.lang),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
          ),
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _s._topSearchCtrl,
          hintText: AppStrings.tr('search_vendor', widget.lang),
          onSearchChanged: (_) => setState(() {}),
        );

        if (isCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topActions,
              const SizedBox(height: 12),
              titleBlock,
            ],
          );
        }
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: 12),
                  addBtn,
                ],
              ),
              const SizedBox(height: 12),
              topActions,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(child: titleBlock),
                  const SizedBox(width: 14),
                  addBtn,
                ],
              ),
            ),
            const SizedBox(width: 16),
            Flexible(child: topActions),
          ],
        );
      },
    );
  }
}
