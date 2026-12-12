import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:lefuego/src/bluetooth/heater_driver.dart';
import 'package:lefuego/src/bluetooth/radio.dart';

// Fakes for everything below the app's Bluetooth layer. No test in this
// repository touches a radio: the phone is a [FakeRadio], and the heater at
// the far end is a [FakeHcalory] that answers with the frames the heater
// library keeps in `test/vectors/hcalory/`, which were captured from a real
// heater.

/// The bytes written as lower-case hex with no spaces.
Uint8List bytesOf(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

/// [bytes] as lower-case hex with no spaces.
String hexOf(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// The heater library's own folder, as this app's package configuration
/// resolves it. The vectors are part of the library's repository, so they
/// are there on any machine that has run `flutter pub get`.
Directory _libraryRoot() {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final package = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .singleWhere((p) => p['name'] == 'aio_cdh_dart');
  final root = Uri.parse(package['rootUri'] as String);
  return Directory.fromUri(
    root.isAbsolute
        ? root
        : Directory('.dart_tool').absolute.uri.resolveUri(root),
  );
}

List<Map<String, dynamic>> _vectors(String name) {
  final file = File('${_libraryRoot().path}/test/vectors/hcalory/$name');
  final doc = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return (doc['frames'] as List).cast<Map<String, dynamic>>();
}

final List<Map<String, dynamic>> _statusVectors = _vectors(
  'status_frames.json',
);
final List<Map<String, dynamic>> _commandVectors = _vectors(
  'command_frames.json',
);

Map<String, dynamic> _labelled(
  List<Map<String, dynamic>> frames,
  String label,
) => frames.singleWhere(
  (frame) => frame['label'] == label,
  orElse: () => throw StateError('No vector labelled "$label"'),
);

/// The hex of the captured status frame with exactly this [label].
String statusHex(String label) =>
    _labelled(_statusVectors, label)['hex'] as String;

/// The hex of the captured command frame with exactly this [label].
String commandHex(String label) =>
    _labelled(_commandVectors, label)['hex'] as String;

/// The hex of the heater's captured reply to the command [label].
String replyHex(String label) =>
    (_labelled(_commandVectors, label)['reply'] as Map)['hex'] as String;

/// What the Hcalory driver reads from the status frame [hex]: the frame
/// through the library's codec and its status reading, which is what its
/// session does with every frame a heater sends.
HeaterState hcaloryReading(String hex) {
  final frame = switch (HcaloryCodec.decode(bytesOf(hex))) {
    HcaloryAccepted(:final frame) => frame,
    final HcaloryRejected rejected => throw StateError('$rejected'),
  };
  final status = HcaloryStatus.tryParse(frame);
  if (status == null) throw StateError('Not a status frame: $hex');
  return status.toHeaterState();
}

/// [hex] with bytes replaced and the checksum put right, for the cases no
/// capture covers. A test that uses it says so.
String withByte(String hex, Map<int, int> changes) {
  final bytes = bytesOf(hex);
  changes.forEach((index, value) => bytes[index] = value);
  var sum = 0;
  for (var i = 8; i < bytes.length - 1; i++) {
    sum += bytes[i];
  }
  bytes[bytes.length - 1] = sum & 0xFF;
  return hexOf(bytes);
}

// Labels of the captured frames the tests name.
const offAfterManualStop =
    'Off after a manual stop: setpoint byte 0, auto start-stop off';
const standbyAfterAutoStop =
    'Standby after an auto stop: mode 0, setpoint 22 kept, auto start-stop on';
const heating25C = 'Heating, temperature mode, setpoint 25 C';
const heating104F = 'Heating, temperature mode, Fahrenheit: setpoint 104 F';
const gearLevel5 = 'Heating, gear mode, level 5';
const shutDownManual =
    'Shut-down step 1 (44) after the off button: fuel pump only, '
    'setpoint byte 0';
const fanOnlyLevel10 = 'Fan only (C1), mode 3, fan level 10';
const gearLevel1BeforeFault =
    'Heating, gear mode, level 1: the last frame captured before the fault';
const faultE08 =
    'Fault (FF), byte 21 is 08, while the controller showed E08: first '
    'frame captured, body at 10 C';
// The frames of 2026-12-11 around a fault: the single shut-down frame
// that came between heating and the second E08 fault, the first frame of
// that fault, the first frame of a fault with code 10, and the first frame
// after a fault cleared.
const stopBeforeFaultE08 =
    'Shut-down step 2 (45) with mode 0 and no stop sent: the one frame '
    'between heating and the fault E08';
const faultE08AsItBegan =
    'Fault (FF), byte 21 is 08: first frame of a fault seen to begin, a '
    'second after 45, body at 64 C';
const faultE10 =
    'Fault (FF), byte 21 is 0A (code 10): first frame, straight after '
    'start-up step 4 (87) in a start that never lit';
const startAfterFault =
    'Start-up step 1 (80) straight after a fault: first frame after the '
    'fault cleared, 1.2 s after button 02';

const pinVector = 'PIN 0000';
const clockVector = 'Clock: 18:40:15, Tuesday';
const buttonOffVector = 'Button 01: off';
const buttonOnVector = 'Button 02: on';
const buttonGearVector = 'Button 07: gear mode';

/// The service the captured heater advertises, in full.
const String hcaloryService = '0000bd39-0000-1000-8000-00805f9b34fb';

/// A made-up identifier and name for the heater in these tests. The name
/// has the shape the library's detection knows, `Heater` and four digits.
const String heaterId = 'test-heater-1';
const String heaterName = 'Heater0000';

/// An advertisement as the captured heater sends it.
RadioAdvert hcaloryAdvert({
  String id = heaterId,
  String? name = heaterName,
  int rssi = -55,
  List<String> services = const [hcaloryService],
}) => RadioAdvert(id: id, name: name, serviceUuids: services, rssi: rssi);

/// One end of a connection the test holds: what was written, and a way to
/// make the heater speak or go away.
class FakeLink implements RadioLink {
  FakeLink({this.maxWriteLength = 244});

  final StreamController<Uint8List> _incoming = StreamController<Uint8List>();

  /// Every packet written, as hex, in order.
  final List<String> writes = [];

  /// When set, every write fails with it.
  Object? writeError;

  /// When true, a write never completes: the phone does not answer.
  bool hangs = false;

  /// Called with each packet written, after it is recorded.
  void Function(String hex)? onWrite;

  /// Called once when the connection ends, from either side.
  void Function()? onClosed;

  bool closed = false;

  @override
  final int maxWriteLength;

  @override
  Stream<Uint8List> get notifications => _incoming.stream;

  @override
  Future<void> write(Uint8List bytes, {required bool withResponse}) async {
    final error = writeError;
    if (error != null) throw error;
    if (hangs) return Completer<void>().future;
    final hex = hexOf(bytes);
    writes.add(hex);
    onWrite?.call(hex);
  }

  /// The heater sends one notification.
  void notify(String hex) {
    if (!_incoming.isClosed) _incoming.add(bytesOf(hex));
  }

  /// The connection goes away from the far end.
  void drop() {
    if (closed) return;
    closed = true;
    onClosed?.call();
    if (!_incoming.isClosed) unawaited(_incoming.close());
  }

  @override
  Future<void> close() async => drop();

  /// The packets written that are not the PIN or the clock: the commands.
  /// The PIN and the clock are what the library's session sends by itself
  /// to open and hold the link.
  List<String> get commands => [
    for (final hex in writes)
      if (!_isLinkKeeping(hex)) hex,
  ];
}

/// Whether [hex] is a PIN frame (data point 0C) or a clock frame (0A).
bool _isLinkKeeping(String hex) {
  final dataPoint = hex.substring(16, 18);
  return dataPoint == '0c' || dataPoint == '0a';
}

/// The phone's radio, with no Bluetooth behind it.
class FakeRadio implements BleRadio {
  FakeRadio({this.radioState = RadioState.on});

  /// What [state] answers.
  RadioState radioState;

  /// What [authorize] answers, and what [state] becomes when it is yes.
  bool grants = true;
  RadioState afterGrant = RadioState.on;

  int stateAsked = 0;
  int authorizeAsked = 0;
  int settingsOpened = 0;

  /// How often a scan was started, and whether one runs now.
  int scansStarted = 0;
  bool get scanning => _scan != null;
  StreamController<RadioAdvert>? _scan;

  /// The devices in reach: while a scan runs, each is heard shortly after
  /// it starts and every half second after that.
  final List<RadioAdvert> nearby = [];
  Timer? _advertising;

  /// When set, the next scan fails with it instead of running.
  Object? scanError;

  /// Every device a connection was asked for, in order.
  final List<String> connects = [];

  /// The link each connection gets. A test sets [onConnect] to script the
  /// far end, or [connectError] to make connecting fail.
  final List<FakeLink> links = [];
  void Function(FakeLink link)? onConnect;
  RadioException? connectError;

  /// When set, a connection completes only once this does.
  Completer<void>? connectGate;

  /// Whether a scan was running when a connection was asked for. It must
  /// not be.
  bool connectedWhileScanning = false;

  @override
  Future<RadioState> state() async {
    stateAsked++;
    return radioState;
  }

  @override
  Future<bool> authorize() async {
    authorizeAsked++;
    if (grants) radioState = afterGrant;
    return grants;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Stream<RadioAdvert> scan() {
    late final StreamController<RadioAdvert> out;
    out = StreamController<RadioAdvert>(
      onListen: () {
        scansStarted++;
        final error = scanError;
        if (error != null) {
          scanError = null;
          out.addError(error);
          return;
        }
        _scan = out;
        void advertise() {
          for (final advert in nearby.toList()) {
            if (identical(_scan, out)) out.add(advert);
          }
        }

        _advertising?.cancel();
        _advertising = Timer(const Duration(milliseconds: 100), () {
          advertise();
          _advertising = Timer.periodic(
            const Duration(milliseconds: 500),
            (_) => advertise(),
          );
        });
      },
      // Stopping takes a moment on a phone too.
      onCancel: () async {
        if (identical(_scan, out)) {
          _scan = null;
          _advertising?.cancel();
          _advertising = null;
        }
      },
    );
    return out.stream;
  }

  /// The running scan hears [advert]. Without a scan nothing is heard.
  void hear(RadioAdvert advert) => _scan?.add(advert);

  @override
  Future<RadioLink> connect(
    String id, {
    required String service,
    required String notify,
    required String write,
  }) async {
    connects.add(id);
    if (scanning) connectedWhileScanning = true;
    await connectGate?.future;
    final error = connectError;
    if (error != null) throw error;
    final link = FakeLink();
    links.add(link);
    onConnect?.call(link);
    return link;
  }
}

/// An Hcalory heater at the far end of a [FakeLink]. It answers the PIN
/// with the captured reply and then pushes a captured status frame once a
/// second, as the real one was seen to.
class FakeHcalory {
  FakeHcalory({this.status = offAfterManualStop, this.acceptsPin = true});

  /// The label of the status frame it pushes.
  String status;

  /// Whether it accepts the PIN. A refusal has not been captured: it is
  /// the captured reply with its last content byte 00 instead of 01, which
  /// is how the library's own tests build it.
  bool acceptsPin;

  /// Whether it says anything at all after the PIN.
  bool answers = true;

  /// Whether it keeps pushing status frames after the first.
  bool keepsTalking = true;

  /// The link it is on now.
  FakeLink? link;
  Timer? _pushing;

  /// Takes the far end of [link].
  void attach(FakeLink link) {
    _pushing?.cancel();
    this.link = link;
    link.onClosed = () => _pushing?.cancel();
    link.onWrite = (hex) {
      if (hex.substring(16, 18) != '0c' || !answers) return;
      if (acceptsPin) {
        link.notify(replyHex(pinVector));
        link.notify(statusHex(status));
        _pushing?.cancel();
        _pushing = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (link.closed || !identical(this.link, link)) {
            timer.cancel();
          } else if (keepsTalking) {
            link.notify(statusHex(status));
          }
        });
      } else {
        link.notify(withByte(replyHex(pinVector), {17: 0x00}));
      }
    };
  }

  /// Pushes the captured status frame [label] now, and from now on.
  void push(String label) {
    status = label;
    link?.notify(statusHex(label));
  }
}

/// The driver the tests add real heaters with.
const HeaterDriver hcalory = HeaterDriver.hcalory;
