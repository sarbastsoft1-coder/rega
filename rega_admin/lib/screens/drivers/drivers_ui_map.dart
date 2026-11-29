part of '../drivers_screen.dart';

mixin _DriversScreenUiMap on _DriversScreenStateAccess {
  // ============================================================================
  // Right Card: شوێنی ماتۆرسواران (Couriers Live Map Card)
  // ============================================================================
  Widget _buildCouriersMapCard() {
    final mapHeight = math.min(380.0, math.max(220.0, MediaQuery.sizeOf(context).height * 0.42));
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Location Pin + شوێنی ماتۆرسواران, Expand Icon
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.location_on_rounded, size: 18, color: AdminSurfaces.of(context).textPrimary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          AppStrings.tr('couriers_map', widget.lang),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: AdminSurfaces.of(context).textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    _s._regaMapKey.currentState?.moveTo(_DriversScreenState._driversMapCenter, zoom: 14.2);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.crop_free_rounded, size: 18, color: RC.fg(Color(0xFF64748B))),
                  ),
                ),
              ],
            ),
          ),

          // Interactive Map Canvas (Customer Map Style)
          SizedBox(
            height: mapHeight,
            child: RegaStandardMap(
              key: _s._regaMapKey,
              center: _DriversScreenState._driversMapCenter,
              zoom: 13.8,
              showCustomerControls: true,
              markers: _s._buildDriversMapMarkers(),
            ),
          ),

          // Map Legend at bottom
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 12,
              runSpacing: 8,
              children: [
                _LegendItem(
                  color: RC.bg(Color(0xFF16A34A)),
                  text: '${AppStrings.tr('active', widget.lang)} ($_s._activeDriversKPI)',
                ),
                _LegendItem(
                  color: RC.bg(Color(0xFFEA580C)),
                  text: '${AppStrings.tr('kpi_in_delivery', widget.lang)} ($_s._inDeliveryKPI)',
                ),
                _LegendItem(
                  color: AdminSurfaces.of(context).textTertiary,
                  text: '${AppStrings.tr('inactive', widget.lang)} (${AppStrings.digits(_s._couriers.where((c) => c.status == 'offline').length, widget.lang)})',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
