import 'package:flutter/material.dart';

class SoundVisualizer extends StatelessWidget {
  final List<double> amplitudes; // 0.0..1.0
  const SoundVisualizer({super.key, required this.amplitudes});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SoundPainter(amplitudes),
      size: Size.infinite,
    );
  }
}

class _SoundPainter extends CustomPainter {
  final List<double> amps;
  _SoundPainter(this.amps);

  @override
  void paint(Canvas canvas, Size size) {
    if (amps.isEmpty) return;

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.blueAccent;

    final barCount = amps.length;
    final barWidth = size.width / barCount;

    for (int i = 0; i < barCount; i++) {
      final amp = amps[i].clamp(0.0, 1.0);
      final barHeight = amp * size.height;
      final left = i * barWidth;
      final top = (size.height - barHeight) / 2;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth * 0.8, barHeight),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SoundPainter oldDelegate) => oldDelegate.amps != amps;
}