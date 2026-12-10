import 'package:flutter/widgets.dart';

/// One lit dot on the grid: [col] columns right and [row] rows down from
/// the top-left of its block. A column can be negative: the minus sign of a
/// two-digit reading sits left of the first digit cell.
typedef Dot = ({int col, int row});

/// The distance between dot centres, in logical pixels.
const double dotPitch = 8;

/// The diameter of a dot, in logical pixels.
const double dotSize = 7;

// One dot grid for every number: 8 px pitch, 7 px dots. The big digits are
// the 10 Pixel Bold patterns (strokes two dots wide, ten rows tall). The
// small glyphs are three by five with strokes one dot wide, on the same
// grid.
//
// ATTRIBUTION, keep with these patterns and in the app's open-source notices:
// the big digit patterns are derived from the font "10 Pixel" Bold,
// designed by MagicType (www.magictype.in).
// Copyright 2023 The 10 Pixel Project Authors (https://github.com/magictype/10-pixel).
// Licensed under the SIL Open Font License, Version 1.1 (https://scripts.sil.org/OFL).
const Map<String, List<String>> bigGlyphs = {
  '0': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    'XX..XX',
    'XX..XX',
    'XX..XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
  '1': [
    '..XX..',
    'XXXX..',
    'XXXX..',
    '..XX..',
    '..XX..',
    '..XX..',
    '..XX..',
    '..XX..',
    'XXXXXX',
    'XXXXXX',
  ],
  '2': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    '....XX',
    '...XXX',
    '.XXXX.',
    'XXX...',
    'XX....',
    'XXXXXX',
    'XXXXXX',
  ],
  '3': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    '....XX',
    '..XXX.',
    '..XXXX',
    '....XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
  '4': [
    'XX..XX.',
    'XX..XX.',
    'XX..XX.',
    'XX..XX.',
    'XX..XX.',
    'XXXXXXX',
    '.XXXXXX',
    '....XX.',
    '....XX.',
    '....XX.',
  ],
  '5': [
    'XXXXXX',
    'XXXXXX',
    'XX..XX',
    'XX....',
    'XXXXX.',
    'XXXXXX',
    '....XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
  '6': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    'XX....',
    'XXXXX.',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
  '7': [
    'XXXXXX',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    '....XX',
    '...XX.',
    '...XX.',
    '..XX..',
    '..XX..',
    '..XX..',
  ],
  '8': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
  '9': [
    '.XXXX.',
    'XXXXXX',
    'XX..XX',
    'XX..XX',
    'XXXXXX',
    '.XXXXX',
    '....XX',
    'XX..XX',
    'XXXXXX',
    '.XXXX.',
  ],
};

/// Shown in each big digit cell when there is no reading.
const List<String> bigDash = [
  '......',
  '......',
  '......',
  '......',
  '.XXXX.',
  '.XXXX.',
  '......',
  '......',
  '......',
  '......',
];

/// The minus sign of a big reading, two rows tall.
const List<String> bigMinus = ['XXX', 'XXX'];

/// The small glyphs: three columns by five rows, strokes one dot wide.
const Map<String, List<String>> smallGlyphs = {
  '0': ['XXX', 'X.X', 'X.X', 'X.X', 'XXX'],
  '1': ['.X.', 'XX.', '.X.', '.X.', 'XXX'],
  '2': ['XXX', '..X', 'XXX', 'X..', 'XXX'],
  '3': ['XXX', '..X', 'XXX', '..X', 'XXX'],
  '4': ['X.X', 'X.X', 'XXX', '..X', '..X'],
  '5': ['XXX', 'X..', 'XXX', '..X', 'XXX'],
  '6': ['XXX', 'X..', 'XXX', 'X.X', 'XXX'],
  '7': ['XXX', '..X', '..X', '..X', '..X'],
  '8': ['XXX', 'X.X', 'XXX', 'X.X', 'XXX'],
  '9': ['XXX', 'X.X', 'XXX', '..X', 'XXX'],
  'C': ['.XX', 'X..', 'X..', 'X..', '.XX'],
  'F': ['XXX', 'X..', 'XX.', 'X..', 'X..'],
  '°': ['.X.', 'X.X', '.X.'],
};

/// A small dash, for a setpoint that is not known.
const List<String> smallDash = ['...', '...', 'XXX'];

void _put(List<Dot> dots, List<String> pattern, int col, int row) {
  for (var r = 0; r < pattern.length; r++) {
    final line = pattern[r];
    for (var i = 0; i < line.length; i++) {
      if (line[i] == 'X') dots.add((col: col + i, row: row + r));
    }
  }
}

/// The big cabin reading: where its dots go and how wide it came out.
@immutable
class CabinDots {
  const CabinDots._({
    required this.dots,
    required this.wide,
    required this.unitCol,
  });

  /// Lays out [value] (a whole number of degrees, or null for no reading)
  /// with the unit stacked beside it: the degree sign level with the top
  /// row and the letter on the bottom rows.
  ///
  /// Two digits fill two eight-column cells starting at column 1. A single
  /// digit sits in the second cell. A third digit (100 °F and over) squeezes
  /// in by starting one column further left. A minus sign sits before the
  /// first digit. Only the last three digits of a longer number are drawn.
  factory CabinDots.layout({required int? value, required bool fahrenheit}) {
    final dots = <Dot>[];
    final digits = value == null ? const <String>[] : _lastDigits(value, 3);
    final wide = digits.length > 2;
    final cellCols = wide
        ? const [0, 7, 15]
        : (digits.length == 2 ? const [1, 9] : const [9]);
    for (var i = 0; i < digits.length; i++) {
      _put(dots, bigGlyphs[digits[i]]!, cellCols[i], 0);
    }
    if (value == null) {
      _put(dots, bigDash, 1, 0);
      _put(dots, bigDash, 9, 0);
    } else if (value < 0 && !wide) {
      _put(dots, bigMinus, digits.length == 2 ? -3 : 5, 4);
    }
    final unitCol = wide ? 23 : 17;
    _put(dots, smallGlyphs['°']!, unitCol, 0);
    _put(dots, smallGlyphs[fahrenheit ? 'F' : 'C']!, unitCol, 5);
    return CabinDots._(
      dots: List.unmodifiable(dots),
      wide: wide,
      unitCol: unitCol,
    );
  }

  /// The slot the reading is drawn in, in logical pixels. The dots start
  /// [topInset] down so they sit where the font's did.
  static const Size slot = Size(192, 96);

  /// The gap above the first dot row inside [slot].
  static const double topInset = 8;

  final List<Dot> dots;

  /// Whether the reading has three digits.
  final bool wide;

  /// The column the unit starts at.
  final int unitCol;

  /// The left edge of the first digit, in logical pixels from the slot's
  /// left edge. The label above and the icon row below start here.
  double get contentLeft => wide ? 0 : dotPitch;

  /// The right edge of the unit, in logical pixels from the slot's left
  /// edge.
  double get contentRight => (unitCol + 3) * dotPitch - (dotPitch - dotSize);

  /// The width from the first digit to the unit.
  double get contentWidth => contentRight - contentLeft;
}

/// The small setpoint value: [value] in small glyphs with one empty column
/// between them, centred in an eleven-column strip. With [degree] a degree
/// sign follows the digits. A null [value] gives two dashes.
List<Dot> setpointDots({required int? value, required bool degree}) {
  final dots = <Dot>[];
  final patterns = <List<String>>[
    if (value == null) ...[
      smallDash,
      smallDash,
    ] else ...[
      for (final digit in _lastDigits(value, 3)) smallGlyphs[digit]!,
      if (degree) smallGlyphs['°']!,
    ],
  ];
  var col = (setpointColumns - (patterns.length * 4 - 1)) ~/ 2;
  for (final pattern in patterns) {
    _put(dots, pattern, col, 0);
    col += 4;
  }
  return List.unmodifiable(dots);
}

/// A reading for a heater's card in the list: [value] in small glyphs with
/// a degree sign, and how many columns it takes. Two digits and the sign
/// fill the prototype's eleven columns; a minus sign or a third digit
/// makes it wider. A null [value] gives no dots.
({List<Dot> dots, int columns}) cardReadingDots(int? value) {
  if (value == null) return (dots: const <Dot>[], columns: setpointColumns);
  final patterns = <List<String>>[
    if (value < 0) smallDash,
    for (final digit in _lastDigits(value, 3)) smallGlyphs[digit]!,
    smallGlyphs['°']!,
  ];
  final dots = <Dot>[];
  var col = 0;
  for (final pattern in patterns) {
    _put(dots, pattern, col, 0);
    col += 4;
  }
  return (dots: List.unmodifiable(dots), columns: patterns.length * 4 - 1);
}

/// One digit of a PIN, in small glyphs from column 0.
List<Dot> pinDigitDots(String digit) {
  final dots = <Dot>[];
  _put(dots, smallGlyphs[digit]!, 0, 0);
  return List.unmodifiable(dots);
}

/// How many columns the setpoint strip has.
const int setpointColumns = 11;

/// The slot the setpoint value is drawn in.
const Size setpointSlot = Size(88, 40);

List<String> _lastDigits(int value, int count) {
  final all = value.abs().toString().split('');
  return all.length <= count ? all : all.sublist(all.length - count);
}

/// Paints a list of dots on the 8 px grid.
class DotMatrixPainter extends CustomPainter {
  const DotMatrixPainter({
    required this.dots,
    required this.color,
    this.topInset = 0,
  });

  final List<Dot> dots;
  final Color color;

  /// The gap above row 0, in logical pixels.
  final double topInset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    const radius = dotSize / 2;
    for (final dot in dots) {
      canvas.drawCircle(
        Offset(
          dot.col * dotPitch + radius,
          topInset + dot.row * dotPitch + radius,
        ),
        radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(DotMatrixPainter oldDelegate) =>
      !identical(oldDelegate.dots, dots) ||
      oldDelegate.color != color ||
      oldDelegate.topInset != topInset;
}
