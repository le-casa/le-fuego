import 'package:flutter/foundation.dart';

/// Whether the app was built with `--dart-define=LEFUEGO_DEV=true`.
const bool devFlag = bool.fromEnvironment('LEFUEGO_DEV');

/// Whether the hidden developer gestures exist in this build: a long press
/// on the headline for a sample fault, a long press on the cabin reading
/// for the other unit.
///
/// True in a debug build, and in any build made with
/// `--dart-define=LEFUEGO_DEV=true`, so a release-mode test build on a
/// phone can still show faults and Fahrenheit. It is a compile-time
/// constant: in a plain release build it is false and the code behind the
/// gestures is dropped.
const bool devGesturesEnabled = kDebugMode || devFlag;
