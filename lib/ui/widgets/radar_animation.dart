import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// Animated radar pulse effect indicating active RFID/NFC scanning.
class RadarAnimation extends StatefulWidget {
  final bool isScanning;
  final double size;

  const RadarAnimation({
    super.key,
    required this.isScanning,
    this.size = 220,
  });

  @override
  State<RadarAnimation> createState() => _RadarAnimationState();
}

class _RadarAnimationState extends State<RadarAnimation> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    if (widget.isScanning) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant RadarAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isScanning && _controller.isAnimating) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Concentric pulse waves
          if (widget.isScanning)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return CustomPaint(
                  size: Size(widget.size, widget.size),
                  painter: _RadarWavesPainter(_controller.value),
                );
              },
            ),

          // Center NFC Sensor Glow Circle
          Container(
            width: widget.size * 0.45,
            height: widget.size * 0.45,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.isScanning
                  ? AppTheme.cyanAccent.withValues(alpha: 0.15)
                  : AppTheme.darkCard,
              border: Border.all(
                color: widget.isScanning ? AppTheme.cyanAccent : AppTheme.darkBorder,
                width: 2,
              ),
              boxShadow: widget.isScanning
                  ? [
                      BoxShadow(
                        color: AppTheme.cyanAccent.withValues(alpha: 0.35),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ]
                  : [],
            ),
            child: Icon(
              Icons.nfc,
              size: widget.size * 0.22,
              color: widget.isScanning ? AppTheme.cyanAccent : Colors.white38,
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarWavesPainter extends CustomPainter {
  final double progress;

  _RadarWavesPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    const ringCount = 3;
    for (int i = 0; i < ringCount; i++) {
      final currentProgress = (progress + (i / ringCount)) % 1.0;
      final radius = (size.width * 0.25) + currentProgress * (maxRadius - (size.width * 0.25));
      final opacity = (1.0 - currentProgress).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = AppTheme.cyanAccent.withValues(alpha: opacity * 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;

      canvas.drawCircle(center, radius, paint);

      final fillPaint = Paint()
        ..color = AppTheme.cyanAccent.withValues(alpha: opacity * 0.05)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(center, radius, fillPaint);
    }

    // Scanning sweep line
    final angle = progress * 2 * math.pi;
    final sweepPaint = Paint()
      ..color = AppTheme.cyanAccent.withValues(alpha: 0.4)
      ..strokeWidth = 2.0;

    final targetX = center.dx + math.cos(angle) * maxRadius;
    final targetY = center.dy + math.sin(angle) * maxRadius;
    canvas.drawLine(center, Offset(targetX, targetY), sweepPaint);
  }

  @override
  bool shouldRepaint(covariant _RadarWavesPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
