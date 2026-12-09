import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lefuego/src/heater/dot_matrix.dart';

/// Draws [dots] as rows of `X` and `.`, columns [fromCol] up to [toCol].
List<String> art(
  List<Dot> dots, {
  int fromCol = 0,
  required int toCol,
  required int rows,
}) {
  final lit = {for (final d in dots) (d.col, d.row)};
  return [
    for (var r = 0; r < rows; r++)
      [for (var c = fromCol; c < toCol; c++) lit.contains((c, r)) ? 'X' : '.']
          .join(),
  ];
}

void main() {
  group('the big cabin reading', () {
    test('two digits fill both cells, with the unit stacked beside them', () {
      final cabin = CabinDots.layout(value: 12, fahrenheit: false);
      expect(art(cabin.dots, toCol: 20, rows: 10), [
        '...XX.....XXXX....X.',
        '.XXXX....XXXXXX..X.X',
        '.XXXX....XX..XX...X.',
        '...XX........XX.....',
        '...XX.......XXX.....',
        '...XX.....XXXX....XX',
        '...XX....XXX.....X..',
        '...XX....XX......X..',
        '.XXXXXX..XXXXXX..X..',
        '.XXXXXX..XXXXXX...XX',
      ]);
      expect(cabin.dots, hasLength(83));
      expect(cabin.wide, isFalse);
      expect(cabin.contentLeft, 8);
      expect(cabin.contentWidth, 151);
    });

    test('a single digit sits in the second cell', () {
      final cabin = CabinDots.layout(value: 7, fahrenheit: false);
      expect(art(cabin.dots, toCol: 20, rows: 10), [
        '.........XXXXXX...X.',
        '.........XXXXXX..X.X',
        '.........XX..XX...X.',
        '.........XX..XX.....',
        '.............XX.....',
        '............XX....XX',
        '............XX...X..',
        '...........XX....X..',
        '...........XX....X..',
        '...........XX.....XX',
      ]);
    });

    test('a minus sign sits before a single digit', () {
      final cabin = CabinDots.layout(value: -5, fahrenheit: false);
      expect(art(cabin.dots, toCol: 20, rows: 10), [
        '.........XXXXXX...X.',
        '.........XXXXXX..X.X',
        '.........XX..XX...X.',
        '.........XX.........',
        '.....XXX.XXXXX......',
        '.....XXX.XXXXXX...XX',
        '.............XX..X..',
        '.........XX..XX..X..',
        '.........XXXXXX..X..',
        '..........XXXX....XX',
      ]);
    });

    test('a minus sign sits left of the first cell before two digits', () {
      final cabin = CabinDots.layout(value: -12, fahrenheit: false);
      expect(art(cabin.dots, fromCol: -3, toCol: 20, rows: 10), [
        '......XX.....XXXX....X.',
        '....XXXX....XXXXXX..X.X',
        '....XXXX....XX..XX...X.',
        '......XX........XX.....',
        'XXX...XX.......XXX.....',
        'XXX...XX.....XXXX....XX',
        '......XX....XXX.....X..',
        '......XX....XX......X..',
        '....XXXXXX..XXXXXX..X..',
        '....XXXXXX..XXXXXX...XX',
      ]);
    });

    test('a third digit starts one column further left, in Fahrenheit', () {
      final cabin = CabinDots.layout(value: 104, fahrenheit: true);
      expect(art(cabin.dots, toCol: 26, rows: 10), [
        '..XX....XXXX...XX..XX...X.',
        'XXXX...XXXXXX..XX..XX..X.X',
        'XXXX...XX..XX..XX..XX...X.',
        '..XX...XX..XX..XX..XX.....',
        '..XX...XX..XX..XX..XX.....',
        '..XX...XX..XX..XXXXXXX.XXX',
        '..XX...XX..XX...XXXXXX.X..',
        '..XX...XX..XX......XX..XX.',
        'XXXXXX.XXXXXX......XX..X..',
        'XXXXXX..XXXX.......XX..X..',
      ]);
      expect(cabin.wide, isTrue);
      expect(cabin.contentLeft, 0);
      expect(cabin.contentWidth, 207);
    });

    test('no reading shows a dash in each cell', () {
      final cabin = CabinDots.layout(value: null, fahrenheit: false);
      expect(art(cabin.dots, toCol: 20, rows: 10), [
        '..................X.',
        '.................X.X',
        '..................X.',
        '....................',
        '..XXXX....XXXX......',
        '..XXXX....XXXX....XX',
        '.................X..',
        '.................X..',
        '.................X..',
        '..................XX',
      ]);
    });

    test('every dot stays on the ten rows of the slot', () {
      for (var value = -40; value <= 230; value++) {
        for (final fahrenheit in [false, true]) {
          final cabin = CabinDots.layout(value: value, fahrenheit: fahrenheit);
          for (final dot in cabin.dots) {
            expect(dot.row, inInclusiveRange(0, 9), reason: '$value');
            expect(dot.col, inInclusiveRange(-3, 25), reason: '$value');
          }
          expect(cabin.dots.toSet(), hasLength(cabin.dots.length));
        }
      }
    });
  });

  group('the small setpoint value', () {
    test('a temperature is centred with its degree sign', () {
      expect(art(setpointDots(value: 21, degree: true), toCol: 11, rows: 5), [
        'XXX..X...X.',
        '..X.XX..X.X',
        'XXX..X...X.',
        'X....X.....',
        'XXX.XXX....',
      ]);
    });

    test('a level of one digit is centred', () {
      expect(art(setpointDots(value: 5, degree: false), toCol: 11, rows: 5), [
        '....XXX....',
        '....X......',
        '....XXX....',
        '......X....',
        '....XXX....',
      ]);
    });

    test('level ten is centred', () {
      expect(art(setpointDots(value: 10, degree: false), toCol: 11, rows: 5), [
        '...X..XXX..',
        '..XX..X.X..',
        '...X..X.X..',
        '...X..X.X..',
        '..XXX.XXX..',
      ]);
    });

    test('an unknown setpoint is two dashes', () {
      expect(art(setpointDots(value: null, degree: true), toCol: 11, rows: 5), [
        '...........',
        '...........',
        '..XXX.XXX..',
        '...........',
        '...........',
      ]);
    });

    test('every setpoint the heater can hold fits the eleven columns', () {
      for (var value = 0; value <= 99; value++) {
        for (final degree in [false, true]) {
          for (final dot in setpointDots(value: value, degree: degree)) {
            expect(dot.col, inInclusiveRange(0, setpointColumns - 1));
            expect(dot.row, inInclusiveRange(0, 4));
          }
        }
      }
    });
  });

  group('the glyph tables match the prototype', () {
    final source = File('design/prototype/Main.dc.html').readAsStringSync();

    Map<String, List<String>> table(String name) {
      final body = RegExp(
        'const $name = \\{(.*?)\\n\\};',
        dotAll: true,
      ).firstMatch(source)!.group(1)!;
      return {
        for (final entry in RegExp(
          r"'(.)': \[(.*?)\]",
          dotAll: true,
        ).allMatches(body))
          entry.group(1)!: [
            for (final row in RegExp(r"'([.X]+)'").allMatches(entry.group(2)!))
              row.group(1)!,
          ],
      };
    }

    test('big digits', () {
      expect(bigGlyphs, table('BIG'));
      expect(bigGlyphs.keys, hasLength(10));
    });

    test('small glyphs', () {
      expect(smallGlyphs, table('SMALL'));
      expect(smallGlyphs.keys, hasLength(13));
    });
  });
}
