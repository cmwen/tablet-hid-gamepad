enum ControllerLayout {
  full('full', 'Full'),
  switchStyle('switch-style', 'Switch-style'),
  simpleRpg('simple-rpg', 'Simple RPG');

  const ControllerLayout(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static ControllerLayout fromStorageKey(Object? key) => values.firstWhere(
    (layout) => layout.storageKey == key,
    orElse: () => ControllerLayout.full,
  );

  /// Face button usages in visual order: north, east, south, west.
  /// Button numbers are generic HID usages; hosts decide their game meaning.
  List<int> get faceButtonIds => switch (this) {
    full => [3, 1, 0, 2],
    switchStyle => [2, 0, 1, 3],
    simpleRpg => [0, 1],
  };

  List<String> get faceButtonLabels => switch (this) {
    full => ['Y', 'B', 'A', 'X'],
    switchStyle => ['X', 'A', 'B', 'Y'],
    simpleRpg => ['CONFIRM', 'CANCEL'],
  };
}

const simpleRpgMenuButtonId = 7;
