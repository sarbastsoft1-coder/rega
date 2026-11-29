part of '../drivers_screen.dart';

mixin _DriversScreenUiFilters on _DriversScreenStateAccess {
  // ============================================================================
  // Filter Bar (Calendar, City, Status)
  // ============================================================================
  Widget _buildFilterBar() {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Date Dropdown: 'ئەمڕۆ'
        _buildDropdownPill(
          value: _s._selectedDate,
          items: [
            'today',
            'yesterday',
            'days7',
            'this_month',
          ],
          labels: [
            AppStrings.tr('today', widget.lang),
            AppStrings.tr('yesterday', widget.lang),
            AppStrings.tr('days_7', widget.lang),
            AppStrings.tr('this_month', widget.lang),
          ],
          onChanged: (v) => setState(() => _s._selectedDate = v ?? 'today'),
        ),
        _buildDropdownPill(
          value: _s._selectedCity,
          items: ['all', ...AppStrings.knownCitiesKu],
          labels: [
            AppStrings.tr('all_cities', widget.lang),
            for (final c in AppStrings.knownCitiesKu) AppStrings.cityLabel(c, widget.lang),
          ],
          onChanged: (v) => setState(() => _s._selectedCity = v ?? 'all'),
        ),
        _buildDropdownPill(
          value: _s._selectedStatus,
          items: const ['all', 'active', 'on_the_way', 'offline'],
          labels: [
            AppStrings.tr('all_statuses', widget.lang),
            AppStrings.tr('active', widget.lang),
            AppStrings.tr('kpi_in_delivery', widget.lang),
            AppStrings.tr('inactive', widget.lang),
          ],
          onChanged: (v) => setState(() => _s._selectedStatus = v ?? 'all'),
        ),
      ],
    );
  }

  Widget _buildDropdownPill({
    required String value,
    required List<String> items,
    List<String>? labels,
    required ValueChanged<String?> onChanged,
  }) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 38, minWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: surfaces.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: surfaces.textSecondary),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: surfaces.textPrimary,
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
}
