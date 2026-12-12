import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// A few faults to show on the simulated heater, in the order a long press
/// on the headline steps through them.
///
/// Debug builds and LEFUEGO_DEV builds only: nothing refers to this list in
/// a plain release build, so it is left out of one. The first four are
/// numbered as an Hcalory heater numbers those faults; the last is a code
/// no heater has.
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
    category: HeaterErrorCategory.voltage,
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
