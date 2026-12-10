import 'package:flutter/foundation.dart';

/// What kind of heater a saved heater is.
enum HeaterKind {
  /// A real heater, reached over Bluetooth.
  real,

  /// The demo heater every build offers, so the app can be used with no
  /// hardware.
  demo,

  /// A simulated heater "found" by the developer scanner.
  simulated,
}

/// A heater the user has added, as it is kept between runs of the app.
@immutable
class SavedHeater {
  const SavedHeater({
    required this.id,
    required this.name,
    required this.kind,
    this.pin,
    this.family,
  });

  /// What tells this heater from every other saved one. For a real heater
  /// it is the identifier this phone gives its Bluetooth device.
  final String id;

  /// The name the user knows it by. It starts as the heater's own name and
  /// can be changed in Settings.
  final String name;

  final HeaterKind kind;

  /// The four digits typed for this heater, or null when none were asked
  /// for.
  final String? pin;

  /// The protocol family a real heater speaks, which picks its driver.
  /// Null for a demo or simulated heater.
  final String? family;

  SavedHeater copyWith({String? name, String? pin}) => SavedHeater(
    id: id,
    name: name ?? this.name,
    kind: kind,
    pin: pin ?? this.pin,
    family: family,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    if (pin != null) 'pin': pin,
    if (family != null) 'family': family,
  };

  /// Reads what [toJson] wrote, or null when [json] is not a heater this
  /// version knows.
  static SavedHeater? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final kind = HeaterKind.values.where((k) => k.name == json['kind']);
    final pin = json['pin'];
    final family = json['family'];
    if (id is! String || name is! String || kind.isEmpty) return null;
    // A real heater is no use without knowing which driver it takes.
    if (kind.first == HeaterKind.real && family is! String) return null;
    return SavedHeater(
      id: id,
      name: name,
      kind: kind.first,
      pin: pin is String ? pin : null,
      family: family is String ? family : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedHeater &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.pin == pin &&
      other.family == family;

  @override
  int get hashCode => Object.hash(id, name, kind, pin, family);
}
