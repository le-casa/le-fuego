import 'package:aio_cdh_dart/aio_cdh_dart.dart';

/// What the screen says about a fault: the error's name, shown in bold, and
/// what to do about it.
typedef ErrorCopy = ({String name, String advice});

/// The name and advice for a fault, chosen by its category.
///
/// The number a heater shows is never used to pick the wording: the same
/// number means different faults in different protocol families.
///
/// Draft wording. Ten entries are the prototype's. A supply voltage out
/// of range either way, carbon monoxide and the unknown fault have no
/// entry in the prototype, so those three were written for the app and
/// still need a review.
ErrorCopy errorCopyFor(HeaterErrorCategory category) {
  return switch (category) {
    HeaterErrorCategory.voltageLow => (
      name: 'Supply voltage too low.',
      advice: 'Charge the battery or check the power cable, then try again.',
    ),
    HeaterErrorCategory.voltageHigh => (
      name: 'Supply voltage too high.',
      advice: 'Check the charger or alternator output, then try again.',
    ),
    HeaterErrorCategory.voltage => (
      name: 'Supply voltage out of range.',
      advice: 'Check the battery and its charging voltage, then try again.',
    ),
    HeaterErrorCategory.glowPlug => (
      name: 'Glow plug fault.',
      advice:
          'The glow plug or its wiring has failed. '
          'Check its connector, then try again.',
    ),
    HeaterErrorCategory.fuelPump => (
      name: 'Fuel pump fault.',
      advice:
          'Check the pump plug and the wiring under the vehicle, '
          'then try again.',
    ),
    HeaterErrorCategory.overheat => (
      name: 'Overheating.',
      advice:
          'The heater got too hot. Clear the air inlet and outlet, '
          'let it cool, then try again.',
    ),
    HeaterErrorCategory.fan => (
      name: 'Fan motor fault.',
      advice:
          'The fan is not turning as it should. '
          'Check nothing blocks it, then try again.',
    ),
    HeaterErrorCategory.communication => (
      name: 'Communication fault.',
      advice:
          'The controller lost contact with the heater. '
          'Check the cable between them.',
    ),
    HeaterErrorCategory.flameOut => (
      name: 'Flame went out.',
      advice:
          'The heater stopped. Check there is fuel in the tank, '
          'then try again.',
    ),
    HeaterErrorCategory.sensor => (
      name: 'Temperature sensor fault.',
      advice:
          'A sensor on the heater body has failed. '
          'Check its connector, then try again.',
    ),
    HeaterErrorCategory.ignitionFailure => (
      name: 'Failed to start.',
      advice:
          'The heater did not light. '
          'Check the fuel supply and the exhaust, then try again.',
    ),
    HeaterErrorCategory.carbonMonoxide => (
      name: 'Carbon monoxide alarm.',
      advice:
          'Open doors and windows and get into fresh air. '
          'Leave the heater off until it has been checked.',
    ),
    HeaterErrorCategory.unknown => (
      name: 'Unknown fault.',
      advice:
          'The heater reports a fault this app has no name for. '
          'Look the code up in the heater’s manual.',
    ),
  };
}

/// What to say about a fault the heater gave no code for. There is no
/// kind of fault to name and no number to look up, however well the
/// heater's codes are known.
const ErrorCopy noCodeErrorCopy = (
  name: 'Fault reported.',
  advice:
      'The heater gave no code. Check its own display and manual '
      'before trying again.',
);

/// The name and advice for a fault on a heater whose codes are reported
/// but not established: the code is said as the heater gave it, and what
/// it might mean is said as a lead, never as a fact.
///
/// The heater library's notes for such a family say which codes exist and
/// that what each means is not confirmed, so the category is only good
/// for a "may".
ErrorCopy unconfirmedErrorCopy(HeaterError? error) {
  if (error == null) return noCodeErrorCopy;
  final name = 'Fault code ${error.displayCode}.';
  final may = switch (error.category) {
    HeaterErrorCategory.voltageLow => 'a low supply voltage',
    HeaterErrorCategory.voltageHigh => 'a high supply voltage',
    HeaterErrorCategory.voltage => 'a supply voltage out of range',
    HeaterErrorCategory.glowPlug => 'a glow plug fault',
    HeaterErrorCategory.fuelPump => 'a fuel pump fault',
    HeaterErrorCategory.overheat => 'overheating',
    HeaterErrorCategory.fan => 'a fan motor fault',
    HeaterErrorCategory.communication => 'a communication fault',
    HeaterErrorCategory.flameOut => 'the flame going out',
    HeaterErrorCategory.sensor => 'a sensor fault',
    HeaterErrorCategory.ignitionFailure => 'a failed start',
    HeaterErrorCategory.carbonMonoxide => 'a carbon monoxide alarm',
    HeaterErrorCategory.unknown => null,
  };
  if (may == null) {
    return (
      name: name,
      advice:
          'This app has no name for this code. Check the heater’s own '
          'display and manual before trying again.',
    );
  }
  if (error.category == HeaterErrorCategory.carbonMonoxide) {
    // Not confirmed either, but the careful reading of a maybe here is to
    // act on it.
    return (
      name: name,
      advice:
          'It may be $may; that is not confirmed for this heater. To be '
          'safe, get fresh air and leave it off.',
    );
  }
  return (
    name: name,
    advice:
        'It may mean $may; that is not confirmed for this heater. Check '
        'its own display and manual.',
  );
}

/// The digits of the code the heater's own display shows, for the
/// "Error NN" headline: `E08` and `E-08` both give `08`. A display code
/// with no digits in it is returned as it is.
String errorNumber(HeaterError error) {
  final digits = error.displayCode.replaceAll(RegExp('[^0-9]'), '');
  return digits.isEmpty ? error.displayCode.trim() : digits;
}
