import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../ui/kit.dart';

/// Changes the name a saved heater is shown under.
class NameScreen extends StatefulWidget {
  const NameScreen({
    super.key,
    required this.name,
    required this.onBack,
    required this.onSave,
  });

  final String name;
  final VoidCallback onBack;
  final ValueChanged<String> onSave;

  /// The longest name that can be typed.
  static const int maxLength = 30;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  late final TextEditingController _text = TextEditingController(
    text: widget.name,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _valid => _text.text.trim().isNotEmpty;

  void _save() {
    if (_valid) widget.onSave(_text.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final t = tokensOf(context);
    final style = LeFuegoText.spartan(size: 17, lineHeight: 22, color: t.ink);
    return ScreenFrame(
      child: Padding(
        // Keeps the button above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHeader(
              title: 'Name',
              onBack: widget.onBack,
              backLabel: 'Back to settings',
            ),
            const SizedBox(height: 12),
            const StatusBlock(
              headline: 'Heater name',
              body:
                  'What this heater is called in the app. Nothing on the '
                  'heater itself changes.',
            ),
            const SizedBox(height: 12),
            Container(
              height: 56,
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(color: t.ink, width: 2),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: _text,
                  autofocus: true,
                  maxLength: NameScreen.maxLength,
                  maxLines: 1,
                  style: style,
                  cursorColor: t.ink,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    counterText: '',
                    hintText: 'Heater name',
                    hintStyle: style.copyWith(color: t.muted),
                  ),
                ),
              ),
            ),
            const Spacer(),
            const SizedBox(height: 12),
            BigButton(label: 'Save', onPressed: _valid ? _save : null),
          ],
        ),
      ),
    );
  }
}
