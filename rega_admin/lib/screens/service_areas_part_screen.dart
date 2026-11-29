import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/theme/app_theme.dart';
import '../rega_i18n.dart';
import 'catalog_zones_screen.dart';
import 'service_cities_screen.dart';

/// Top-level sidebar hub: work cities + neighborhoods/areas.
class ServiceAreasPartScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const ServiceAreasPartScreen({
    super.key,
    required this.api,
    required this.lang,
  });

  @override
  State<ServiceAreasPartScreen> createState() => _ServiceAreasPartScreenState();
}

class _ServiceAreasPartScreenState extends State<ServiceAreasPartScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = AdminSurfaces.of(context);
    return Column(
      children: [
        Material(
          color: surfaces.elevated,
          child: TabBar(
            controller: _tabs,
            indicatorColor: RegaColors.orange,
            indicatorWeight: 2.5,
            labelColor: RegaColors.orange,
            unselectedLabelColor: surfaces.textSecondary,
            labelStyle: const TextStyle(
              fontFamily: 'NotoKufiArabic',
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontFamily: 'NotoKufiArabic',
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: [
              Tab(text: tx('شارەکانی کار')),
              Tab(text: tx('گەڕەکەکان / ناوچەکان')),
            ],
          ),
        ),
        Divider(height: 1, color: surfaces.border),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ServiceCitiesScreen(api: widget.api, lang: widget.lang),
              CatalogZonesScreen(
                api: widget.api,
                lang: widget.lang,
                mode: CatalogZonesMode.zones,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
