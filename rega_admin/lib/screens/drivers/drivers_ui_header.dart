part of '../drivers_screen.dart';

mixin _DriversScreenUiHeader on _DriversScreenStateAccess {
  // ============================================================================
  // 1. Top Header Widget
  // ============================================================================
  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 860;
        final titleWidget = Text(
          AppStrings.tr('drivers_title', widget.lang),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: constraints.maxWidth < 400 ? 18 : 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: AdminSurfaces.of(context).textPrimary,
          ),
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _s._searchCtrl,
          hintText: AppStrings.tr('search_courier', widget.lang),
          onSearchChanged: (_) => setState(() {}),
        );

        if (constraints.maxWidth < AdminBreakpoints.headerCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topActions,
              const SizedBox(height: 12),
              titleWidget,
            ],
          );
        } else if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleWidget,
              const SizedBox(height: 12),
              topActions,
            ],
          );
        } else {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleWidget),
              const SizedBox(width: 12),
              Flexible(child: topActions),
            ],
          );
        }
      },
    );
  }
}
