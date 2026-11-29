part of '../stores_screen.dart';

mixin _StoresScreenUiTable on _StoresScreenStateAccess {
  // ============================================================================
  // 4. MAIN VENDORS TABLE CARD (Matching Screenshot)
  // ============================================================================
  Widget _buildVendorsTableCard(List<VendorItem> list) {
    // Show top 5 records for page 1
    final pagedList = list.take(5).toList();
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Container(
      decoration: BoxDecoration(
        color: AdminSurfaces.of(context).card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminSurfaces.of(context).hairline),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Cards on phone + small tablet; table from ~720px up.
              final useCards = constraints.maxWidth < 720;
              if (useCards) {
                return Column(
                  children: [
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.storefront_outlined, size: 40, color: RC.fg(Color(0xFFCBD5E1))),
                              const SizedBox(height: 10),
                              Text(
                                _s._t('no_vendors'),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF94A3B8))),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ...pagedList.map(_s._buildVendorMobileCard),
                  ],
                );
              }
              final tableWidth = constraints.maxWidth > 980 ? constraints.maxWidth : 980.0;
              return Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        // Table Headers
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          decoration: BoxDecoration(
                            color: AdminSurfaces.of(context).mutedFill,
                            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                            border: Border(bottom: BorderSide(color: AdminSurfaces.of(context).hairline)),
                          ),
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: Text(_s._t('col_vendor'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(_s._t('cuisine_type'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(_s._t('city'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(_s._t('col_mobile'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(_s._t('kpi_today_orders'), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(_s._t('status'), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(_s._t('col_action'), textAlign: TextAlign.end, style: _headerStyle)),
                            ],
                          ),
                        ),

                        // Table Rows
                        if (list.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.storefront_outlined, size: 40, color: RC.fg(Color(0xFFCBD5E1))),
                                  const SizedBox(height: 10),
                                  Text(
                                    _s._t('no_vendors'),
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF94A3B8))),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: pagedList.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: AdminSurfaces.of(context).hairline),
                            itemBuilder: (context, index) {
                              final v = pagedList[index];
                              final selected = _s._selectedIds.contains(v.id);
                              return Material(
                                color: selected
                                    ? RegaColors.orange.withValues(alpha: 0.08)
                                    : Colors.transparent,
                                child: InkWell(
                                  onTap: _s._selectionMode
                                      ? () => _s._toggleVendorSelected(v.id)
                                      : null,
                                  child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                child: Row(
                                  children: [
                                    if (_s._selectionMode)
                                      Padding(
                                        padding: const EdgeInsetsDirectional.only(end: 8),
                                        child: BulkSelectBadge(
                                          selected: selected,
                                          onChanged: (_) => _s._toggleVendorSelected(v.id),
                                        ),
                                      ),
                                    // 1. Vendor Name, Subtitle, and Thumbnail
                                    Expanded(
                                      flex: 3,
                                      child: Row(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.network(
                                              v.imageUrl,
                                              width: 38,
                                              height: 38,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Container(
                                                width: 38,
                                                height: 38,
                                                decoration: BoxDecoration(
                                                  color: AdminSurfaces.of(context).chipFill,
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Icon(Icons.storefront_rounded, size: 20, color: RC.fg(Color(0xFF94A3B8))),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Flexible(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  tx(v.name),
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                    color: RC.fg(Color(0xFF1E293B)),
                                                  ),
                                                ),
                                                if (v.subtitle.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    tx(v.subtitle),
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: AdminSurfaces.of(context).textTertiary,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 2. Food Type
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        tx(_s._vendorCuisineLabel(v)),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.start,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AdminSurfaces.of(context).textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 3. City
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        tx(AppStrings.cityLabel(v.city, _s._lang)),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.start,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AdminSurfaces.of(context).textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 4. Phone
                                    Expanded(
                                      flex: 3,
                                      child: Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            tx(v.phone),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AdminSurfaces.of(context).textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 5. Today Orders
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        tx(_s._d(v.todayOrders)),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AdminSurfaces.of(context).textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 6. Status
                                    Expanded(
                                      flex: 2,
                                      child: Center(child: _buildStatusBadge(v.status, compact: true)),
                                    ),
                                    const SizedBox(width: 8),

                                    // 7. Actions [✏️] [👁] [🗑]
                                    Expanded(
                                      flex: 2,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          InkWell(
                                            onTap: () => _s._showVendorDetailsDialog(v),
                                            borderRadius: BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: AdminSurfaces.of(context).chipFill,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Icon(Icons.visibility_outlined, size: 16, color: RC.fg(Color(0xFF475569))),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          InkWell(
                                            onTap: () => _s._showAddVendorDialog(existing: v),
                                            borderRadius: BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: AdminSurfaces.of(context).chipFill,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Icon(Icons.edit_outlined, size: 16, color: RC.fg(Color(0xFF475569))),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          InkWell(
                                            onTap: () => _s._confirmDeleteVendor(v),
                                            borderRadius: BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.all(6),
                                              decoration: BoxDecoration(
                                                color: AdminSurfaces.of(context).chipFill,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Icon(Icons.delete_outline, size: 16, color: RC.fg(Color(0xFFDC2626))),
                                            ),
                                          ),
                                        ],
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

          // Pagination Footer
          LayoutBuilder(
            builder: (context, constraints) {
              final narrowFooter = constraints.maxWidth < 480;
              return Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: narrowFooter ? 12 : 20,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: AdminSurfaces.of(context).hairline)),
                ),
                child: Wrap(
                  alignment: narrowFooter ? WrapAlignment.center : WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Text(
                      AppStrings.trParams('showing_of', _s._lang, {
                        'shown': _s._d(pagedList.length),
                        'total': _s._d(list.length),
                        'unit': _s._t('nav_stores'),
                      }),
                      textAlign: narrowFooter ? TextAlign.center : TextAlign.start,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AdminSurfaces.of(context).textSecondary,
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildPageNavBtn(
                            icon: isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                            onTap: () {},
                          ),
                          const SizedBox(width: 4),
                          _buildPageNumberBtn(page: 1, active: _s._currentPage == 1),
                          const SizedBox(width: 4),
                          _buildPageNumberBtn(page: 2, active: _s._currentPage == 2),
                          const SizedBox(width: 4),
                          _buildPageNumberBtn(page: 3, active: _s._currentPage == 3),
                          const SizedBox(width: 4),
                          _buildPageNumberBtn(page: 4, active: _s._currentPage == 4),
                          const SizedBox(width: 4),
                          _buildPageNumberBtn(page: 5, active: _s._currentPage == 5),
                          const SizedBox(width: 4),
                          _buildPageNavBtn(
                            icon: isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                            onTap: () {},
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status, {bool compact = false}) {
    final isActive = status == 'active';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 3 : 4),
      decoration: BoxDecoration(
        color: isActive ? RC.bg(Color(0xFFDCFCE7)) : RC.bg(Color(0xFFFEF3C7)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        tx(AppStrings.statusLabel(status, _s._lang)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: compact ? 10.5 : 11.5,
          fontWeight: FontWeight.w800,
          color: isActive ? RC.bg(Color(0xFF16A34A)) : RC.bg(Color(0xFFD97706)),
        ),
      ),
    );
  }

  Widget _buildPageNumberBtn({required int page, required bool active}) {
    return InkWell(
      onTap: () => setState(() => _s._currentPage = page),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? RC.bg(Color(0xFFEA580C)) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            tx('$page'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : RC.fg(const Color(0xFF64748B)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageNavBtn({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Icon(icon, size: 18, color: RC.fg(Color(0xFF94A3B8))),
        ),
      ),
    );
  }

  TextStyle get _headerStyle => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: AdminSurfaces.of(context).textSecondary,
  );
}

