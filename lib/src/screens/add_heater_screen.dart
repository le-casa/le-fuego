import 'dart:async';

import 'package:flutter/widgets.dart';

import '../bluetooth/bluetooth_access.dart';
import '../bluetooth/heater_scanner.dart';
import '../heater/heater_icons.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// Add a heater: the heaters found nearby, the demo heater, and help for a
/// heater that is not listed.
///
/// What the screen says follows the search honestly: Bluetooth refused,
/// Bluetooth switched off, searching, and what was found each have their
/// own words, and a build that cannot search says so and lists nothing.
/// It never looks busy for nothing and never shows a heater that is not
/// there. The demo heater's row is always there and needs no hardware.
///
/// When Bluetooth was refused or is off, the screen looks again by itself
/// each time the app comes back to the front, so coming back from the
/// phone's settings needs no further tap.
class AddHeaterScreen extends StatefulWidget {
  const AddHeaterScreen({
    super.key,
    required this.scanner,
    required this.bluetooth,
    required this.onChoose,
    required this.onDemo,
    required this.onNotListed,
    this.onBack,
  });

  final HeaterScanner scanner;
  final BluetoothAccess bluetooth;
  final ValueChanged<FoundHeater> onChoose;
  final VoidCallback onDemo;
  final VoidCallback onNotListed;

  /// Null on first run, when there is nothing behind this screen.
  final VoidCallback? onBack;

  @override
  State<AddHeaterScreen> createState() => _AddHeaterScreenState();
}

enum _Search { cannot, notAllowed, off, unavailable, searching, done }

class _AddHeaterScreenState extends State<AddHeaterScreen>
    with WidgetsBindingObserver {
  _Search _search = _Search.cannot;
  List<FoundHeater> _found = const [];
  StreamSubscription<List<FoundHeater>>? _results;

  /// Counts the searches, so the answer to an old one is dropped.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_results?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_search == _Search.notAllowed ||
        _search == _Search.off ||
        _search == _Search.unavailable) {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    final run = ++_run;
    unawaited(_results?.cancel());
    _results = null;
    if (!widget.scanner.canSearch) {
      setState(() => _search = _Search.cannot);
      return;
    }
    setState(() {
      _search = _Search.searching;
      _found = const [];
    });
    final answer = await widget.bluetooth.request();
    if (!mounted || run != _run) return;
    final blocked = switch (answer) {
      BluetoothAnswer.allowed => null,
      BluetoothAnswer.denied => _Search.notAllowed,
      BluetoothAnswer.off => _Search.off,
      BluetoothAnswer.unavailable => _Search.unavailable,
    };
    if (blocked != null) {
      setState(() => _search = blocked);
      return;
    }
    _results = widget.scanner.search().listen(
      (found) {
        if (mounted && run == _run) setState(() => _found = found);
      },
      onDone: () {
        if (mounted && run == _run) setState(() => _search = _Search.done);
      },
    );
  }

  (String, String) get _status => switch (_search) {
    _Search.cannot => (
      'No search yet',
      'This version cannot search for Bluetooth heaters yet. Try the demo '
          'heater below.',
    ),
    _Search.notAllowed => (
      'Not allowed',
      "Le'Fuego is not allowed to use Bluetooth, so it cannot look for "
          "heaters. Allow it in the phone's settings.",
    ),
    _Search.off => (
      'Bluetooth is off',
      'Switch Bluetooth on in the phone, then search again. The demo '
          'heater below works without it.',
    ),
    _Search.unavailable => (
      'No Bluetooth',
      "This phone's Bluetooth did not answer. Search again, or try the "
          'demo heater below.',
    ),
    _Search.searching => (
      'Searching',
      "Switch the heater's controller on and stay within a few metres.",
    ),
    _Search.done =>
      _found.isEmpty
          ? (
              'None found',
              "No heater answered. Switch the heater's controller on, close "
                  "the maker's own app, stay close and search again.",
            )
          : (
              '${_found.length} found',
              'Tap a heater to add it, or search again if yours is missing.',
            ),
  };

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final (headline, body) = _status;
    return ScreenFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScreenHeader(title: 'Add a heater', onBack: widget.onBack),
          const SizedBox(height: 12),
          StatusBlock(headline: headline, body: body),
          const SizedBox(height: 12),
          const SectionLabel('Found nearby'),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final heater in _found) ...[
                  _FoundRow(
                    tokens: t,
                    heater: heater,
                    onTap: () => widget.onChoose(heater),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_found.isEmpty && _search != _Search.searching) ...[
                  Semantics(
                    container: true,
                    child: SizedBox(
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Bluetooth heaters will appear here.',
                          key: const ValueKey('found-empty'),
                          maxLines: 1,
                          softWrap: false,
                          style: LeFuegoText.spartan(
                            size: 15,
                            lineHeight: 20,
                            color: t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _DemoRow(tokens: t, onTap: widget.onDemo),
              ],
            ),
          ),
          const SizedBox(height: 12),
          LinkButton(
            label: 'My heater is not listed',
            onPressed: widget.onNotListed,
          ),
          const SizedBox(height: 12),
          if (_search == _Search.notAllowed)
            BigButton(
              label: "Open the phone's settings",
              style: BigButtonStyle.secondary,
              onPressed: () => unawaited(widget.bluetooth.openSettings()),
            )
          else
            BigButton(
              label: 'Search again',
              style: BigButtonStyle.secondary,
              onPressed:
                  _search == _Search.cannot || _search == _Search.searching
                  ? null
                  : () => unawaited(_start()),
            ),
        ],
      ),
    );
  }
}

/// One heater the search found: its Bluetooth name, a line about it, its
/// signal and a chevron.
class _FoundRow extends StatelessWidget {
  const _FoundRow({
    required this.tokens,
    required this.heater,
    required this.onTap,
  });

  final LeFuegoTokens tokens;
  final FoundHeater heater;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Tappable(
      onTap: onTap,
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: _RowText(
                tokens: t,
                title: heater.name,
                body: heater.note,
                mono: true,
              ),
            ),
            const SizedBox(width: 12),
            SignalBars(bars: heater.signal.bars),
            const SizedBox(width: 12),
            HeaterIconView(HeaterIcon.chevronRight, size: 16, color: t.muted),
          ],
        ),
      ),
    );
  }
}

/// The demo heater's row, in a dashed outline. Always shown, and it works
/// with no hardware.
class _DemoRow extends StatelessWidget {
  const _DemoRow({required this.tokens, required this.onTap});

  final LeFuegoTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Tappable(
      onTap: onTap,
      child: DashedBorder(
        color: t.ghost,
        radius: 18,
        child: SizedBox(
          height: 76,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _RowText(
                    tokens: t,
                    title: 'Demo heater',
                    body: 'Try the app without a real heater.',
                  ),
                ),
                const SizedBox(width: 12),
                HeaterIconView(
                  HeaterIcon.chevronRight,
                  size: 16,
                  color: t.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RowText extends StatelessWidget {
  const _RowText({
    required this.tokens,
    required this.title,
    required this.body,
    this.mono = false,
  });

  final LeFuegoTokens tokens;
  final String title;
  final String body;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            title,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? LeFuegoText.mono(
                    size: 17,
                    lineHeight: 22,
                    color: t.ink,
                    bold: true,
                  )
                : LeFuegoText.spartan(
                    size: 17,
                    lineHeight: 22,
                    color: t.ink,
                    bold: true,
                  ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          body,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: LeFuegoText.spartan(size: 15, lineHeight: 20, color: t.muted),
        ),
      ],
    );
  }
}
