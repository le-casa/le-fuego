import 'package:aio_cdh_dart/aio_cdh_dart.dart';

import 'harness.dart';

/// One thing the screen has to be able to show.
typedef Scene = ({String name, HeaterState state, String heaterName});

HeaterError _error(HeaterErrorCategory category) => HeaterError(
  category: category,
  rawCode: category.index + 1,
  displayCode: 'E${(category.index + 1).toString().padLeft(2, '0')}',
);

/// Every state the heater screen is checked in: each run phase in both
/// heating modes, every kind of fault, and the awkward readings.
final List<Scene> scenes = [
  for (final mode in HeatingMode.values)
    for (final phase in RunPhase.values)
      if (phase != RunPhase.fault)
        (
          name: '${phase.name}, ${mode.name} mode',
          state: sampleState(phase, heatingMode: mode),
          heaterName: 'Demo heater',
        ),
  for (final category in HeaterErrorCategory.values)
    (
      name: 'fault, ${category.name}',
      state: sampleState(RunPhase.fault, error: _error(category)),
      heaterName: 'Demo heater',
    ),
  (
    name: 'fault with no error object',
    state: sampleState(RunPhase.fault),
    heaterName: 'Demo heater',
  ),
  (
    name: 'no readings at all',
    state: const HeaterState(phase: RunPhase.off),
    heaterName: 'Demo heater',
  ),
  (
    name: 'a hot cabin, three digits in Fahrenheit',
    state: sampleState(RunPhase.running, cabin: 40, body: 250),
    heaterName: 'Demo heater',
  ),
  (
    name: 'a cabin below zero',
    state: sampleState(RunPhase.off, cabin: -5, body: -5),
    heaterName: 'Demo heater',
  ),
  (
    name: 'a cabin far below zero',
    state: sampleState(RunPhase.off, cabin: -25, body: -25, altitude: 4810),
    heaterName: 'Demo heater',
  ),
  (
    name: 'the longest fault text and a long heater name',
    state: sampleState(
      RunPhase.fault,
      error: _error(HeaterErrorCategory.sensor),
    ),
    heaterName: 'Rear cabin heater (Planar 2D)',
  ),
  (
    name: 'setpoints at the top of their ranges',
    state: sampleState(
      RunPhase.ventilating,
      target: 32,
      heatingLevel: 10,
      fanLevel: 10,
    ),
    heaterName: 'Demo heater',
  ),
];
