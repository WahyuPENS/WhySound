class EqPreset {
  final String name;
  final List<double> gains;
  final double preamp;
  final bool isCustom;

  const EqPreset({
    required this.name,
    required this.gains,
    this.preamp = 0,
    this.isCustom = false,
  });

  static const List<String> bandLabels = [
    '65', '92', '131', '185', '262', '370', '523', '740', '1k',
    '1.5k', '2.1k', '3k', '4.2k', '5.9k', '8.4k', '11.8k', '16.7k', '20k',
  ];

  static List<double> flat() => List.filled(18, 0.0);

  static final List<EqPreset> builtIns = [
    EqPreset(name: 'Flat', gains: flat()),
    const EqPreset(
      name: 'Bass Boost',
      gains: [5.5, 5.5, 4.5, 3.5, 2.5, 1.5, 0.5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      preamp: -3.0,
    ),
    const EqPreset(
      name: 'Warm IEM',
      gains: [2.5, 2.5, 2.0, 1.5, 1.0, 0.5, 0, 0, -0.5, -0.5, -1.0, -1.0, -1.5, -1.5, -1.0, -1.0, -0.5, 0],
      preamp: -1.5,
    ),
    const EqPreset(
      name: 'V-Shape',
      gains: [4.0, 3.5, 3.0, 1.5, 0.5, -0.5, -1.5, -2.0, -2.0, -1.0, 0.5, 1.5, 2.5, 3.5, 4.0, 3.5, 3.0, 2.5],
      preamp: -2.5,
    ),
    const EqPreset(
      name: 'Vocal Clear',
      gains: [0, 0, 0, 0, 0, 1.0, 2.0, 3.0, 4.0, 4.0, 3.0, 2.0, 1.0, 0, 0, 0, 0, 0],
      preamp: -2.0,
    ),
    const EqPreset(
      name: 'Rock',
      gains: [4, 4, 3, 2, 1, 0, -1, -2, -2, 0, 2, 3, 4, 4, 3, 3, 2, 2],
      preamp: -2.5,
    ),
    const EqPreset(
      name: 'Pop',
      gains: [-1, -1, 0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0, -1, -1, -1],
      preamp: -1.5,
    ),
    const EqPreset(
      name: 'Treble Air',
      gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5, 5.5, 5.5, 5.5],
      preamp: -2.5,
    ),
  ];

  bool matches(List<double> bands, double otherPreamp) {
    if (bands.length != gains.length) return false;
    if ((preamp - otherPreamp).abs() > 0.1) return false;
    for (var i = 0; i < gains.length; i++) {
      if ((gains[i] - bands[i]).abs() > 0.1) return false;
    }
    return true;
  }
}
