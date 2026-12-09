import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// A few faults to show on the simulated heater, in the order a long press
/// on the headline steps through them.
///
/// Debug builds and LEFUEGO_DEV builds only: nothing refers to this list in
/// a plain release build, so it is left out of one. The codes are made up for the demo and belong to no
/// real heater.
const List<HeaterError> debugSampleFaults = [
  HeaterError(
    category: HeaterErrorCategory.flameOut,
    rawCode: 8,
    displayCode: 'E08',
  ),
  HeaterError(
    category: HeaterErrorCategory.sensor,
    rawCode: 9,
    displayCode: 'E09',
  ),
  HeaterError(
    category: HeaterErrorCategory.voltageLow,
    rawCode: 1,
    displayCode: 'E01',
  ),
  HeaterError(
    category: HeaterErrorCategory.overheat,
    rawCode: 5,
    displayCode: 'E05',
  ),
  HeaterError(
    category: HeaterErrorCategory.unknown,
    rawCode: 42,
    displayCode: 'E42',
  ),
];
