import 'package:flutter/material.dart';

/// Vector WhatsApp logo icon that respects [size] and [color].
class WhatsAppIcon extends StatelessWidget {
  const WhatsAppIcon({
    super.key,
    this.size = 20,
    this.color = const Color(0xFF25D366),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _WhatsAppIconPainter(color: color),
      ),
    );
  }
}

class _WhatsAppIconPainter extends CustomPainter {
  const _WhatsAppIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;

    // Outer speech bubble with bottom-left tail (24x24 viewBox)
    final bubblePath = Path()
      ..moveTo(12.0 * s, 2.2 * s)
      ..cubicTo(6.6 * s, 2.2 * s, 2.2 * s, 6.5 * s, 2.2 * s, 11.8 * s)
      ..cubicTo(2.2 * s, 13.7 * s, 2.8 * s, 15.5 * s, 3.8 * s, 17.0 * s)
      ..lineTo(2.4 * s, 21.6 * s)
      ..lineTo(7.2 * s, 20.2 * s)
      ..cubicTo(8.6 * s, 21.0 * s, 10.3 * s, 21.4 * s, 12.0 * s, 21.4 * s)
      ..cubicTo(17.4 * s, 21.4 * s, 21.8 * s, 17.1 * s, 21.8 * s, 11.8 * s)
      ..cubicTo(21.8 * s, 6.5 * s, 17.4 * s, 2.2 * s, 12.0 * s, 2.2 * s)
      ..close();

    final bubblePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * s
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(bubblePath, bubblePaint);

    // Inner phone handset silhouette
    final phonePath = Path()
      ..moveTo(16.6 * s, 14.5 * s)
      ..cubicTo(16.3 * s, 14.4 * s, 15.0 * s, 13.7 * s, 14.8 * s, 13.6 * s)
      ..cubicTo(14.5 * s, 13.5 * s, 14.3 * s, 13.5 * s, 14.2 * s, 13.7 * s)
      ..cubicTo(14.0 * s, 14.0 * s, 13.5 * s, 14.6 * s, 13.3 * s, 14.7 * s)
      ..cubicTo(13.2 * s, 14.9 * s, 13.0 * s, 14.9 * s, 12.7 * s, 14.8 * s)
      ..cubicTo(12.5 * s, 14.6 * s, 11.7 * s, 14.4 * s, 10.7 * s, 13.5 * s)
      ..cubicTo(10.0 * s, 12.8 * s, 9.5 * s, 12.0 * s, 9.3 * s, 11.8 * s)
      ..cubicTo(9.2 * s, 11.5 * s, 9.3 * s, 11.4 * s, 9.5 * s, 11.2 * s)
      ..cubicTo(9.6 * s, 11.1 * s, 9.8 * s, 10.9 * s, 9.9 * s, 10.7 * s)
      ..cubicTo(10.0 * s, 10.6 * s, 10.1 * s, 10.4 * s, 10.1 * s, 10.3 * s)
      ..cubicTo(10.2 * s, 10.1 * s, 10.2 * s, 10.0 * s, 10.1 * s, 9.8 * s)
      ..cubicTo(10.0 * s, 9.7 * s, 9.5 * s, 8.4 * s, 9.3 * s, 7.9 * s)
      ..cubicTo(9.1 * s, 7.4 * s, 8.9 * s, 7.5 * s, 8.7 * s, 7.5 * s)
      ..lineTo(8.2 * s, 7.5 * s)
      ..cubicTo(8.0 * s, 7.5 * s, 7.7 * s, 7.6 * s, 7.5 * s, 7.8 * s)
      ..cubicTo(7.2 * s, 8.1 * s, 6.5 * s, 8.7 * s, 6.5 * s, 10.0 * s)
      ..cubicTo(6.5 * s, 11.3 * s, 7.5 * s, 12.6 * s, 7.6 * s, 12.7 * s)
      ..cubicTo(7.7 * s, 12.9 * s, 9.5 * s, 15.6 * s, 12.1 * s, 16.7 * s)
      ..cubicTo(14.3 * s, 17.6 * s, 14.8 * s, 17.4 * s, 15.3 * s, 17.4 * s)
      ..cubicTo(15.8 * s, 17.3 * s, 16.8 * s, 16.8 * s, 17.0 * s, 16.2 * s)
      ..cubicTo(17.2 * s, 15.6 * s, 17.2 * s, 15.1 * s, 17.1 * s, 15.0 * s)
      ..cubicTo(17.1 * s, 14.9 * s, 16.9 * s, 14.7 * s, 16.6 * s, 14.5 * s)
      ..close();

    final phonePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(phonePath, phonePaint);
  }

  @override
  bool shouldRepaint(covariant _WhatsAppIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
