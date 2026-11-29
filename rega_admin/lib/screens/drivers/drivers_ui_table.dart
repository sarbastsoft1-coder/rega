part of '../drivers_screen.dart';

mixin _DriversScreenUiTable on _DriversScreenStateAccess {
  // ============================================================================
  // Left Card: Couriers Table Card
  // ============================================================================
  Widget _buildCouriersTableCard() {
    final list = _s._filteredCouriers;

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
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < AdminBreakpoints.phone) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(
                      child: Text(tx('هیچ ماتۆرسوارێک بەردەست نییە'), style: TextStyle(color: RC.fg(Color(0xFF94A3B8)))),
                    ),
                  )
                else
                  ...list.map(_buildCourierMobileCard),
                _s._couriersPaginationFooter(list),
              ],
            );
          }
          final tableWidth = constraints.maxWidth < 760 ? 760.0 : constraints.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Scrollbar(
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
                              Expanded(flex: 3, child: Text(tx('ماتۆرسوار'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(tx('ژمارەی مۆبایل'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(tx('شار'), textAlign: TextAlign.start, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(tx('داواکارییەکانی ئەمڕۆ'), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(tx('دۆخ'), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(tx('کردار'), textAlign: TextAlign.end, style: _headerStyle)),
                            ],
                          ),
                        ),

                        // Table Rows
                        if (list.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(40),
                            child: Center(
                              child: Text(tx('هیچ ماتۆرسوارێک بەردەست نییە'), style: TextStyle(color: RC.fg(Color(0xFF94A3B8)))),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: list.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: AdminSurfaces.of(context).hairline),
                            itemBuilder: (context, index) {
                              final c = list[index];
                              final selected = _s._selectedIds.contains(c.id);
                              return Material(
                                color: selected
                                    ? RegaColors.orange.withValues(alpha: 0.08)
                                    : Colors.transparent,
                                child: InkWell(
                                  onTap: _s._selectionMode
                                      ? () => _s._toggleCourierSelected(c.id)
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
                                          onChanged: (_) => _s._toggleCourierSelected(c.id),
                                        ),
                                      ),
                                    // 1. Driver Name + Avatar
                                    Expanded(
                                      flex: 3,
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 14,
                                            backgroundImage: NetworkImage(c.avatarUrl),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              tx(c.name),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 12.5,
                                                color: RC.fg(Color(0xFF1E293B)),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 2. Phone
                                    Expanded(
                                      flex: 3,
                                      child: Align(
                                        alignment: AlignmentDirectional.centerStart,
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Text(
                                            tx(c.phone),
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

                                    // 3. City
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        tx(c.city),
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

                                    // 4. Today Orders
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        tx('${c.todayOrders}'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AdminSurfaces.of(context).textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // 5. Status
                                    Expanded(
                                      flex: 2,
                                      child: Center(child: _buildStatusBadge(c.status)),
                                    ),
                                    const SizedBox(width: 8),

                                    // 6. Action Buttons [👁] [✏️] [🗑]
                                    Expanded(
                                      flex: 2,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          _s._courierActionBtn(
                                            icon: Icons.visibility_outlined,
                                            iconColor: RC.fg(const Color(0xFF475569)),
                                            onTap: () => _s._showCourierDetailsDialog(c),
                                          ),
                                          const SizedBox(width: 6),
                                          _s._courierActionBtn(
                                            icon: Icons.edit_outlined,
                                            iconColor: RC.fg(const Color(0xFF475569)),
                                            onTap: () => _s._showAddCourierDialog(existing: c),
                                          ),
                                          const SizedBox(width: 6),
                                          _s._courierActionBtn(
                                            icon: Icons.delete_outline,
                                            iconColor: RC.fg(const Color(0xFFDC2626)),
                                            onTap: () => _s._confirmDeleteCourier(c),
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
              ),

              _s._couriersPaginationFooter(list),
            ],
          );
        },
      ),
    );
  }

  Widget _couriersPaginationFooter(List<CourierItem> list) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AdminSurfaces.of(context).hairline)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Text(
            tx('${_DriversScreenState._toDigits(list.length)} لە ${_DriversScreenState._toDigits(_s._couriers.length)} دانە نمایش دەکرێت'),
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
  }

  Widget _buildCourierMobileCard(CourierItem c) {
    final surfaces = AdminSurfaces.of(context);
    final selected = _s._selectedIds.contains(c.id);
    return Material(
      color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _s._selectionMode ? () => _s._toggleCourierSelected(c.id) : null,
        child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: surfaces.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_s._selectionMode)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BulkSelectBadge(
                  selected: selected,
                  onChanged: (_) => _s._toggleCourierSelected(c.id),
                ),
              ),
            ),
          Row(
            children: [
              CircleAvatar(radius: 18, backgroundImage: NetworkImage(c.avatarUrl)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tx(c.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
              ),
              const SizedBox(width: 8),
              _buildStatusBadge(c.status),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                tx('${c.city} •'),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  tx(c.phone),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            tx('ئەمڕۆ: ${c.todayOrders} داواکاری'),
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: RC.fg(Color(0xFFEA580C))),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _s._courierActionBtn(
                icon: Icons.visibility_outlined,
                iconColor: RC.fg(const Color(0xFF475569)),
                onTap: () => _s._showCourierDetailsDialog(c),
                size: 34,
                iconSize: 17,
              ),
              const SizedBox(width: 8),
              _s._courierActionBtn(
                icon: Icons.edit_outlined,
                iconColor: RC.fg(const Color(0xFF475569)),
                onTap: () => _s._showAddCourierDialog(existing: c),
                size: 34,
                iconSize: 17,
              ),
              const SizedBox(width: 8),
              _s._courierActionBtn(
                icon: Icons.delete_outline,
                iconColor: RC.fg(const Color(0xFFDC2626)),
                onTap: () => _s._confirmDeleteCourier(c),
                size: 34,
                iconSize: 17,
              ),
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    String label;
    Color bg;
    Color text;

    switch (status) {
      case 'on_the_way':
        label = AppStrings.tr('kpi_in_delivery', widget.lang);
        bg = RC.bg(Color(0xFFFFEDD5));
        text = RC.bg(Color(0xFFEA580C));
        break;
      case 'offline':
        label = AppStrings.tr('inactive', widget.lang);
        bg = RC.bg(Color(0xFFF1F5F9));
        text = RC.bg(Color(0xFF64748B));
        break;
      case 'active':
      default:
        label = AppStrings.tr('active', widget.lang);
        bg = RC.bg(Color(0xFFDCFCE7));
        text = RC.bg(Color(0xFF16A34A));
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        tx(label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: text,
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
          color: active ? RC.bg(Color(0xFF113E2E)) : Colors.transparent,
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
