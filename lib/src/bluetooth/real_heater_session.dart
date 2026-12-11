import 'dart:async';

import 'package:aio_cdh_dart/aio_cdh_dart.dart';
import 'package:flutter/foundation.dart';

import 'heater_connector.dart';
import 'heater_driver.dart';

/// The session of one real heater, for as long as the heater is saved.
///
/// A library session lasts one connection and never reconnects. This one
/// outlives connections: while it is [wanted] it connects, opens the
/// library's session on top, and when the link goes away tries again after
/// a growing wait. The screens hold this object and see one heater whose
/// [link] comes and goes.
///
/// A link that is lost, or a heater that is not found, is tried again for
/// as long as the session is wanted. A PIN the heater does not take is
/// not: it is tried [signInTries] times in all, [signInWait] apart, and
/// then the session stops and [pinNeeded] says so, until [tryPin].
///
/// It sends nothing by itself. Connecting writes only what the library's
/// session writes to open and hold the link. A command goes out only from
/// [send], once, and is never sent again here: not after a failure, not
/// after a reconnect.
class RealHeaterSession implements HeaterSession {
  RealHeaterSession({
    required this.description,
    required this.capabilities,
    required this._connect,
    required this._open,
    this.backoff = defaultBackoff,
    this.signInTries = defaultSignInTries,
    this.signInWait = defaultSignInWait,
  }) : assert(signInTries >= 1);

  /// How often one PIN is tried before the owner is asked: once, and twice
  /// more.
  static const int defaultSignInTries = 3;

  /// The wait between two tries of the same PIN: a few seconds, so the
  /// heater has time to be heard again after the link was let go, and
  /// three tries are still over in well under a minute.
  static const Duration defaultSignInWait = Duration(seconds: 4);

  /// The waits between tries, the last one repeating: 2, 4, 8, 16 and then
  /// 30 seconds. A link that came up starts the list again.
  static const List<Duration> defaultBackoff = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
    Duration(seconds: 30),
  ];

  @override
  final HeaterDescription description;

  @override
  final HeaterCapabilities capabilities;

  final List<Duration> backoff;

  /// How many times a PIN the heater does not take is tried before the
  /// session stops and waits for another, see [pinNeeded].
  final int signInTries;

  /// The wait between two of those tries.
  final Duration signInWait;

  final ConnectAttempt Function() _connect;
  final OpenedSession Function(ByteTransport transport) _open;

  final StreamController<HeaterState> _states =
      StreamController<HeaterState>.broadcast();
  final StreamController<HeaterLink> _links =
      StreamController<HeaterLink>.broadcast();

  /// Why the heater is not connected, or null while it is, while a try is
  /// under way, or when the session is simply not wanted.
  ///
  /// It is [LinkProblem.pinRefused] or [LinkProblem.noAnswer] only once
  /// the session has stopped trying that PIN. Between the tries of one PIN
  /// the session stays [HeaterLink.connecting] and this stays null.
  ValueListenable<LinkProblem?> get problem => _problem;
  final ValueNotifier<LinkProblem?> _problem = ValueNotifier(null);

  /// Whether the session has stopped trying because the heater did not
  /// take the PIN. Nothing more is tried, wanted or not, until [tryPin]:
  /// the same PIN would only be turned down again.
  ValueListenable<bool> get pinNeeded => _pinNeeded;
  final ValueNotifier<bool> _pinNeeded = ValueNotifier(false);

  /// What [problem] was when the session stopped trying.
  LinkProblem? _stoppedAt;

  /// How many tries in a row ended with the PIN not taken.
  int _signInFailures = 0;

  /// Whether the PIN under way gets one try only: one the owner has just
  /// typed and is waiting on.
  bool _once = false;

  HeaterState _state = const HeaterState(phase: RunPhase.unknown);
  HeaterLink _link = HeaterLink.lost;
  bool _wanted = false;
  bool _closed = false;

  /// Counts the tries, so what an old one brings back late is dropped.
  int _try = 0;
  int _failures = 0;
  ConnectAttempt? _attempt;
  Timer? _retry;
  HeaterConnection? _connection;
  HeaterSession? _inner;
  StreamSubscription<HeaterState>? _innerStates;
  StreamSubscription<HeaterLink>? _innerLinks;

  @override
  HeaterLink get link => _link;

  @override
  Stream<HeaterLink> get linkChanges => _links.stream;

  /// The last reading. It is current only while [link] is
  /// [HeaterLink.connected].
  @override
  HeaterState get state => _state;

  @override
  Stream<HeaterState> get states => _states.stream;

  /// The library's session of the current connection, or null between
  /// connections. For what the shared model has no field for.
  HeaterSession? get inner => _inner;

  /// Whether the session is trying to be connected.
  bool get wanted => _wanted;

  /// Says whether the heater should be connected. Wanted, it connects now
  /// and keeps trying; not wanted, it lets go of the connection and stops
  /// trying. The app wants its heaters while it is in the foreground.
  ///
  /// A session that is waiting for a PIN ([pinNeeded]) does not connect
  /// when it is wanted again: it says why and goes on waiting.
  void want(bool wanted) {
    if (_closed || wanted == _wanted) return;
    _wanted = wanted;
    if (!wanted) {
      _letGo();
      _problem.value = null;
      _setLink(HeaterLink.lost);
    } else if (_pinNeeded.value) {
      _problem.value = _stoppedAt;
    } else {
      _failures = 0;
      _begin();
    }
  }

  /// Starts over with the PIN as it is now: for when it has been changed,
  /// or typed again. A link that is up is let go and opened again, and a
  /// session that had stopped trying tries again.
  ///
  /// With [once], the PIN gets a single try and the session waits for
  /// another PIN if anything at all goes wrong: for a PIN the owner has
  /// just typed and is watching. Otherwise it gets [signInTries].
  void tryPin({bool once = false}) {
    if (_closed) return;
    _once = once;
    _signInFailures = 0;
    _stoppedAt = null;
    _pinNeeded.value = false;
    if (!_wanted) return;
    _letGo();
    _failures = 0;
    _begin();
  }

  @override
  Future<void> send(HeaterCommand command) async {
    if (_closed) throw StateError('This session is closed.');
    final inner = _inner;
    if (inner == null) {
      capabilities.validate(command);
      throw HeaterLinkException(_link, 'The heater is not connected.');
    }
    // Once, as it is. What comes of it is the caller's to show.
    await inner.send(command);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _wanted = false;
    _letGo();
    _problem.dispose();
    _pinNeeded.dispose();
    await Future.wait<void>([_states.close(), _links.close()]);
  }

  void _begin() {
    final mine = ++_try;
    _retry?.cancel();
    _retry = null;
    _problem.value = null;
    _setLink(HeaterLink.connecting);
    final attempt = _attempt = _connect();
    attempt.connection.then(
      (connection) {
        if (mine != _try || !_wanted) {
          unawaited(connection.close());
          return;
        }
        _attempt = null;
        _attach(connection);
      },
      onError: (Object error) {
        if (mine != _try || !_wanted) return;
        _attempt = null;
        _failed(
          error is ConnectFailure ? error.problem : LinkProblem.connectFailed,
        );
      },
    );
  }

  void _attach(HeaterConnection connection) {
    final mine = _try;
    _connection = connection;
    final OpenedSession opened;
    try {
      opened = _open(connection);
    } on Object catch (e) {
      // The driver would not open a session at all: a saved PIN that is
      // not four digits, for one. Nothing was written.
      debugPrint('session: could not open: $e');
      _letGo();
      // There is nothing to try again: this PIN cannot be sent at all.
      _stop(LinkProblem.pinRefused);
      return;
    }
    final inner = _inner = opened.session;
    _innerStates = inner.states.listen((state) {
      if (mine != _try || state == _state) return;
      _state = state;
      _states.add(state);
    });
    void follow(HeaterLink link) {
      if (mine != _try) return;
      switch (link) {
        case HeaterLink.connecting:
          break;
        case HeaterLink.connected:
          _failures = 0;
          _signInFailures = 0;
          _once = false;
          if (inner.state != _state) {
            _state = inner.state;
            _states.add(_state);
          }
          _problem.value = null;
          _setLink(HeaterLink.connected);
        case HeaterLink.lost:
          final problem = opened.whyLost();
          _letGo();
          _failed(problem);
      }
    }

    _innerLinks = inner.linkChanges.listen(follow);
    // A session may already stand where it is going, a simulated one for
    // example.
    if (inner.link != HeaterLink.connecting) follow(inner.link);
  }

  /// A try ended without a link, or the link went away.
  void _failed(LinkProblem problem) {
    if (!_wanted) {
      _problem.value = problem;
      _setLink(HeaterLink.lost);
      return;
    }
    // A PIN the owner typed gets one try, whatever went wrong with it.
    if (_once) return _stop(problem);
    if (problem.aboutThePin) {
      // The PIN was not taken. It is tried a few times, a few seconds
      // apart, and then no more: the same PIN would be turned down the
      // same way, and a heater must not be worked on with PINs. Between
      // the tries the session stays "connecting".
      _signInFailures++;
      if (_signInFailures >= signInTries) return _stop(problem);
      _retry = Timer(signInWait, _again);
      return;
    }
    _problem.value = problem;
    _setLink(HeaterLink.lost);
    final wait =
        backoff[_failures < backoff.length ? _failures : backoff.length - 1];
    _failures++;
    _retry = Timer(wait, _again);
  }

  void _again() {
    _retry = null;
    if (_wanted && !_closed) _begin();
  }

  /// Stops trying until another PIN is given, and says why.
  void _stop(LinkProblem problem) {
    _once = false;
    _stoppedAt = problem;
    _problem.value = problem;
    _setLink(HeaterLink.lost);
    _pinNeeded.value = true;
  }

  /// Drops whatever is open or under way. Nothing is written to the heater
  /// to do it.
  void _letGo() {
    _try++;
    _retry?.cancel();
    _retry = null;
    _attempt?.cancel();
    _attempt = null;
    unawaited(_innerStates?.cancel());
    unawaited(_innerLinks?.cancel());
    _innerStates = null;
    _innerLinks = null;
    final inner = _inner;
    final connection = _connection;
    _inner = null;
    _connection = null;
    if (inner != null) unawaited(inner.close());
    if (connection != null) unawaited(connection.close());
  }

  void _setLink(HeaterLink link) {
    if (link == _link || _closed) return;
    _link = link;
    _links.add(link);
  }
}
