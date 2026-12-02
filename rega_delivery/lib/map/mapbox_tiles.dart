import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// Map tiles for flutter_map.
///
/// Uses free ESRI rasters by default so maps stay visible even when a
/// Mapbox token is missing/expired. Carto basemaps now require an API key.
/// Optionally pass a working token:
/// `--dart-define=MAPBOX_TOKEN=pk....`
///
/// Notes:
/// - Studio style `mirnatv33/cmwax4kdy002501sc2w31byoj` is Mapbox **Standard**
///   (empty classic raster tiles) — do not use it with flutter_map.
/// - Stock classic styles (`streets-v12`, `outdoors-v12`, `satellite-streets-v12`)
///   work with the Static Tiles API when [accessToken] is valid.
enum MapboxStyle { streets, dark, outdoors, satellite }

class MapboxTiles {
  /// Optional Mapbox public token. Empty = use free raster basemaps.
  static const String accessToken = String.fromEnvironment(
    'MAPBOX_TOKEN',
    defaultValue: '',
  );

  /// Studio Standard style — use with mapbox_maps_flutter (MapWidget),
  /// not with flutter_map raster TileLayer (returns empty PNGs there).
  static const String customStandardStylePath =
      'mirnatv33/cmwax4kdy002501sc2w31byoj';

  /// Full style URI for Mapbox Maps SDK / GL JS.
  static const String customStandardStyleUri =
      'mapbox://styles/$customStandardStylePath';

  static bool get hasToken => accessToken.trim().isNotEmpty;

  /// ESRI streets — free, CORS open, no API key. Tile order is z/y/x.
  static const String _cartoStreets =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';
  static const String _cartoDark =
      'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}';
  /// ESRI World Imagery — free satellite fallback.
  static const String _esriSatellite =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

  static String _stylePath(MapboxStyle style) {
    return switch (style) {
      MapboxStyle.streets => 'mapbox/streets-v12',
      MapboxStyle.dark => 'mapbox/outdoors-v12',
      MapboxStyle.outdoors => 'mapbox/outdoors-v12',
      MapboxStyle.satellite => 'mapbox/satellite-streets-v12',
    };
  }

  static String freeUrl(MapboxStyle style) {
    return switch (style) {
      MapboxStyle.satellite => _esriSatellite,
      MapboxStyle.dark => _cartoDark,
      MapboxStyle.outdoors => _cartoStreets,
      MapboxStyle.streets => _cartoStreets,
    };
  }

  static String url(MapboxStyle style) {
    if (!hasToken) return freeUrl(style);
    final path = _stylePath(style);
    return 'https://api.mapbox.com/styles/v1/$path/tiles/512/{z}/{x}/{y}@2x'
        '?access_token=$accessToken';
  }

  static TileLayer layer({
    required MapboxStyle style,
    required String userAgentPackageName,
    Key? key,
    MapboxStyle fallbackStyle = MapboxStyle.outdoors,
    TileProvider? tileProvider,
  }) {
    final useMapboxSizing = hasToken;
    return TileLayer(
      key: key ?? ValueKey('${style}_$hasToken'),
      urlTemplate: url(style),
      // Always fall back to free tiles — never to another Mapbox URL that can 401.
      fallbackUrl: freeUrl(style == MapboxStyle.satellite ? style : fallbackStyle),
      userAgentPackageName: userAgentPackageName,
      tileDimension: useMapboxSizing ? 512 : 256,
      zoomOffset: useMapboxSizing ? -1 : 0,
      maxZoom: 22,
      maxNativeZoom: 22,
      tileProvider: tileProvider ?? NetworkTileProvider(),
    );
  }
}
