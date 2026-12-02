/// Map style family for every REGA fullscreen map (raster, no native SDK).
enum RegaMapStyleId { map, satellite, outdoors, dark }

class RegaMapStyles {
  static const RegaMapStyleId defaultPicker = RegaMapStyleId.map;
  static const RegaMapStyleId defaultTracking = RegaMapStyleId.map;

  static String labelKu(RegaMapStyleId id) {
    return switch (id) {
      RegaMapStyleId.map => 'نەخشە',
      RegaMapStyleId.satellite => 'مانگەدەری',
      RegaMapStyleId.outdoors => 'دەرەوە',
      RegaMapStyleId.dark => 'تاریک',
    };
  }

  static String labelEn(RegaMapStyleId id) {
    return switch (id) {
      RegaMapStyleId.map => 'Map',
      RegaMapStyleId.satellite => 'Satellite',
      RegaMapStyleId.outdoors => 'Outdoors',
      RegaMapStyleId.dark => 'Dark',
    };
  }

  static const List<RegaMapStyleId> all = [
    RegaMapStyleId.map,
    RegaMapStyleId.satellite,
    RegaMapStyleId.outdoors,
    RegaMapStyleId.dark,
  ];
}

/// Lets the parent sheet call locate / style without a GlobalKey.
class KalarPickerController {
  Future<void> Function({bool silent})? locateMe;
  Future<void> Function(RegaMapStyleId id)? setStyle;
}
