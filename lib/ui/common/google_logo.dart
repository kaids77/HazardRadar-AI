import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The four-colour Google "G", drawn in code so no image asset is needed. It sits on a
/// white disc so it stays readable on the dark teal buttons and in dark mode.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: CustomPaint(painter: _GPainter()),
    );
  }
}

class _GPainter extends CustomPainter {
  static const _blue = Color(0xFF4285F4);
  static const _green = Color(0xFF34A853);
  static const _yellow = Color(0xFFFBBC05);
  static const _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.22;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (s - stroke) / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double deg(double d) => d * math.pi / 180;
    // Angles start at 3 o'clock and run clockwise. The gap at the right is the G's opening.
    canvas.drawArc(rect, deg(-40), deg(-100), false, paint..color = _red); // top
    canvas.drawArc(rect, deg(-140), deg(-95), false, paint..color = _yellow); // left
    canvas.drawArc(rect, deg(-235), deg(-95), false, paint..color = _green); // bottom
    canvas.drawArc(rect, deg(-330), deg(-30), false, paint..color = _blue); // lower right
    // The crossbar of the G.
    final bar = Paint()..color = _blue;
    canvas.drawRect(
      Rect.fromLTWH(rect.center.dx, rect.center.dy - stroke / 2, rect.right - rect.center.dx + stroke / 2, stroke),
      bar,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
