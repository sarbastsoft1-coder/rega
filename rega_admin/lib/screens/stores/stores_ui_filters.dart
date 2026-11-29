part of '../stores_screen.dart';

mixin _StoresScreenUiFilters on _StoresScreenStateAccess {
  // ============================================================================
  // 3. FILTER BAR (Matching Screenshot with 3 dropdown columns)
  // ============================================================================
  Widget _buildFilterBar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final gap = 12.0;
        // Phone: 1 col · tablet: 2 col · desktop: 3 col
        final cols = w < 480 ? 1 : (w < 800 ? 2 : 3);
        final itemWidth = cols == 1
            ? w
            : AdminBreakpoints.cardWidth(w, cols, gap);

        Widget filterField({
          required String label,
          required Widget child,
        }) {
          return SizedBox(
            width: itemWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx(label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AdminSurfaces.of(context).textSecondary),
                ),
                const SizedBox(height: 6),
                child,
              ],
            ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            filterField(
              label: AppStrings.tr('cuisine_type', widget.lang),
              child: _buildDropdownPill(
                value: _s._cuisineFilterOptions.contains(_s._selectedCuisine)
                    ? _s._selectedCuisine
                    : 'all',
                items: _s._cuisineFilterOptions,
                labels: [
                  for (final c in _s._cuisineFilterOptions)
                    c == 'all' ? AppStrings.tr('all_types', widget.lang) : _s._cuisineLabelForKey(c),
                ],
                onChanged: (v) => setState(() => _s._selectedCuisine = v ?? 'all'),
              ),
            ),
            filterField(
              label: AppStrings.tr('city', widget.lang),
              child: _buildDropdownPill(
                value: _s._selectedCity,
                items: ['all', ...AppStrings.knownCitiesKu],
                labels: [
                  AppStrings.tr('all_cities', widget.lang),
                  for (final c in AppStrings.knownCitiesKu) AppStrings.cityLabel(c, widget.lang),
                ],
                onChanged: (v) => setState(() => _s._selectedCity = v ?? 'all'),
              ),
            ),
            filterField(
              label: AppStrings.tr('status', widget.lang),
              child: _buildDropdownPill(
                value: _s._selectedStatus,
                items: const ['all', 'active', 'under_review'],
                labels: [
                  AppStrings.tr('all_statuses', widget.lang),
                  AppStrings.tr('active', widget.lang),
                  AppStrings.statusLabel('under_review', widget.lang),
                ],
                onChanged: (v) => setState(() => _s._selectedStatus = v ?? 'all'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDropdownPill({
    required String value,
    required List<String> items,
    List<String>? labels,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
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
                  tx(labels != null && i < labels.length ? labels[i] : items[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildVendorMobileCard(VendorItem v) {
    final surfaces = AdminSurfaces.of(context);
    final selected = _s._selectedIds.contains(v.id);
    return Material(
      color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _s._selectionMode ? () => _s._toggleVendorSelected(v.id) : null,
        child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: surfaces.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_s._selectionMode)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: BulkSelectBadge(
                    selected: selected,
                    onChanged: (_) => _s._toggleVendorSelected(v.id),
                  ),
                ),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  v.imageUrl,
                  width: 42,
                  height: 42,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 42,
                    height: 42,
                    color: surfaces.chipFill,
                    child: Icon(Icons.storefront_rounded, size: 22, color: RC.fg(Color(0xFF94A3B8))),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tx(v.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                    if (v.subtitle.isNotEmpty)
                      Text(tx(v.subtitle), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: surfaces.textTertiary)),
                    const SizedBox(height: 4),
                    Text(
                      tx('${_s._vendorCuisineLabel(v)} • ${AppStrings.cityLabel(v.city, _s._lang)}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _s._buildStatusBadge(v.status, compact: true),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(tx(v.phone), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
              ),
              Text(
                tx('${_s._t('today_prefix')} ${_s._d(v.todayOrders)}'),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: RC.fg(Color(0xFFEA580C))),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: () => _s._showVendorDetailsDialog(v),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: surfaces.chipFill, borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.visibility_outlined, size: 17, color: RC.fg(Color(0xFF475569))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _s._showAddVendorDialog(existing: v),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: surfaces.chipFill, borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.edit_outlined, size: 17, color: RC.fg(Color(0xFF475569))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _s._confirmDeleteVendor(v),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: surfaces.chipFill, borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.delete_outline, size: 17, color: RC.fg(Color(0xFFDC2626))),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }
}
