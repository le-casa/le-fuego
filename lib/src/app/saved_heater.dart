import 'package:flutter/foundation.dart';

/// What kind of heater a saved heater is. There is no Bluetooth yet, so
/// both kinds are simulated; real heaters will be a third.
enum HeaterKind {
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
  });

  /// What tells this heater from every other saved one.
  final String id;

  /// The name the user knows it by. It starts as the heater's own name and
  /// can be changed in Settings.
  final String name;

  final HeaterKind kind;

  /// The four digits typed for this heater, or null when none were asked
  /// for.
  final String? pin;

  SavedHeater copyWith({String? name, String? pin}) => SavedHeater(
    id: id,
    name: name ?? this.name,
    kind: kind,
    pin: pin ?? this.pin,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    if (pin != null) 'pin': pin,
  };

  /// Reads what [toJson] wrote, or null when [json] is not a heater this
  /// version knows.
  static SavedHeater? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final kind = HeaterKind.values.where((k) => k.name == json['kind']);
    final pin = json['pin'];
    if (id is! String || name is! String || kind.isEmpty) return null;
    return SavedHeater(
      id: id,
      name: name,
      kind: kind.first,
      pin: pin is String ? pin : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavedHeater &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.pin == pin;

  @override
  int get hashCode => Object.hash(id, name, kind, pin);
}
