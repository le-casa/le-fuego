import 'package:flutter/material.dart';

void main() {
  runApp(const LeFuegoApp());
}

class LeFuegoApp extends StatelessWidget {
  const LeFuegoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(title: "Le'Fuego", home: PlaceholderScreen());
  }
}

/// The only screen for now: the app's name and a note that the real
/// screens are still to come.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFFF4F7F8),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  "Le'Fuego",
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: 'TenPixel',
                    fontSize: 85.71,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF14202A),
                  ),
                ),
              ),
              Text(
                'Design stage. Screens come next.',
                style: TextStyle(color: Color(0xFF4E5C66)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
