import 'dart:async';

import 'package:flutter/widgets.dart';

import '../ui/kit.dart';
import 'pin_screen.dart';

/// A found heater being connected with the PIN to try first, before the
/// owner is asked for anything.
///
/// It says "Connecting" and nothing else while that runs. When the heater
/// takes the PIN, its own screen follows; when it does not, the PIN screen
/// does. Anything else that goes wrong (out of reach, Bluetooth off) is
/// said here, with a button to try again.
class ConnectingScreen extends StatefulWidget {
  const ConnectingScreen({
    super.key,
    required this.title,
    required this.body,
    required this.onConnect,
    required this.onBack,
  });

  /// The header: the heater's own Bluetooth name.
  final String title;

  /// The sentence under "Connecting".
  final String body;

  /// Connects and signs in. It answers null when the app has moved on, to
  /// the heater's screen or to the PIN screen, and otherwise what to say.
  final Future<PinNotice?> Function() onConnect;

  /// Calls the connection off and goes back to the search.
  final VoidCallback onBack;

  @override
  State<ConnectingScreen> createState() => _ConnectingScreenState();
}

class _ConnectingScreenState extends State<ConnectingScreen> {
  /// Why the heater was not connected, or null while it is being tried.
  PinNotice? _failed;

  /// Counts the tries, so the answer to an old one is dropped.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_connect());
  }

  Future<void> _connect() async {
    final run = ++_run;
    if (_failed != null) setState(() => _failed = null);
    final failed = await widget.onConnect();
    if (!mounted || run != _run || failed == null) return;
    setState(() => _failed = failed);
  }

  @override
  Widget build(BuildContext context) {
    final failed = _failed;
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(
            title: widget.title,
            onBack: widget.onBack,
            backLabel: 'Back to the search',
            mono: true,
          ),
          const SizedBox(height: 12),
          StatusBlock(
            headline: failed?.headline ?? 'Connecting',
            body: failed?.body ?? widget.body,
          ),
          const Spacer(),
          // Only when there is something to try again. While the heater is
          // being connected the screen has nothing to press but Back.
          if (failed != null)
            BigButton(
              label: 'Try again',
              style: BigButtonStyle.secondary,
              onPressed: () => unawaited(_connect()),
            ),
        ],
      ),
    );
  }
}
