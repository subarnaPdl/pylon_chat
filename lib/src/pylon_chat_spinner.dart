import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// White spinning arc, shown while the chat loads.
class PylonChatSpinner extends StatefulWidget {
  /// Creates a [PylonChatSpinner].
  const PylonChatSpinner({super.key});

  @override
  State<PylonChatSpinner> createState() => _PylonChatSpinnerState();
}

class _PylonChatSpinnerState extends State<PylonChatSpinner>
    with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _turns.repeat();
  }

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _turns,
    child: const CustomPaint(size: Size.square(32), painter: _ArcPainter()),
  );
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter();

  static const _strokeWidth = 3.0;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
    (Offset.zero & size).deflate(_strokeWidth / 2),
    0,
    math.pi * 1.5,
    false,
    Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _strokeWidth,
  );

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => false;
}
