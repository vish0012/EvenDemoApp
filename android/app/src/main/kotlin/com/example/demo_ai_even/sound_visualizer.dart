import 'package:flutter/material.dart';

class SoundVisualizer extends StatelessWidget {
  final List<double> amplitudes;

  const SoundVisualizer({
    super.key,
    required this.amplitudes,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: WaveformPainter(
        amplitudes: amplitudes,
        waveColor: Theme.of(context).colorScheme.primary,
      ),
      child: Container(),
    );
  }
}

class WaveformPainter extends CustomPainter {
  final List<double> amplitudes;
  final Color waveColor;

  WaveformPainter({required this.amplitudes, required this.waveColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = waveColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final width = size.width;
    final height = size.height;
    final centerY = height / 2;
    final stepX = width / amplitudes.length;

    for (int i = 0; i < amplitudes.length; i++) {
      final barHeight = amplitudes[i] * height;
      final startX = i * stepX;
      canvas.drawLine(Offset(startX, centerY - barHeight / 2), Offset(startX, centerY + barHeight / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    return true;
  }
}