import 'package:flutter/material.dart';
import 'dart:math' as math;

class TiltMonitor extends StatefulWidget {
  final int tiltAngle;
  final bool isAlert;

  const TiltMonitor({
    Key? key,
    required this.tiltAngle,
    required this.isAlert,
  }) : super(key: key);

  @override
  State<TiltMonitor> createState() => _TiltMonitorState();
}

class _TiltMonitorState extends State<TiltMonitor>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  int _currentSign = 1; // 1 for right, -1 for left

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0, end: widget.tiltAngle.toDouble() * _currentSign)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void didUpdateWidget(TiltMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiltAngle != widget.tiltAngle) {
      
      // Heuristic: If we return to ~0, the next movement might be in the opposite direction
      // Without negative values from the ESP32, we just alternate the sign when hitting near-zero
      if (oldWidget.tiltAngle < 5 && widget.tiltAngle >= 5) {
        _currentSign = _currentSign * -1;
      }
      
      _animation = Tween<double>(
        begin: _animation.value,
        end: widget.tiltAngle.toDouble() * _currentSign,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.isAlert
                  ? [Colors.red.withOpacity(0.3), Colors.red.withOpacity(0.1)]
                  : isDark
                      ? [Colors.grey[900]!, Colors.grey[850]!]
                      : [Colors.grey[100]!, Colors.white],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: widget.isAlert
                  ? Colors.red.withOpacity(0.5)
                  : Colors.blue.withOpacity(0.5),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.isAlert
                    ? Colors.red.withOpacity(0.3)
                    : Colors.blue.withOpacity(0.2),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tilt Monitor',
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: widget.isAlert
                          ? Colors.red.withOpacity(0.2)
                          : Colors.blue.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.isAlert ? Colors.red : Colors.blue,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      widget.isAlert ? 'CRITICAL' : 'NORMAL',
                      style: TextStyle(
                        color: widget.isAlert ? Colors.red : Colors.blue,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Stack(
                alignment: Alignment.topCenter,
                children: [
                  // Degree readout sits cleanly above the circle canvas
                  Column(
                    children: [
                      Text(
                        'Tilt Angle',
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black45,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_animation.value.abs().toInt()}°',
                        style: TextStyle(
                          color: widget.isAlert ? Colors.red : Colors.blue,
                          fontSize: 44,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'degrees',
                        style: TextStyle(
                          color: isDark ? Colors.white60 : Colors.black45,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  // Canvas pushed down so circle doesn't overlap text
                  Padding(
                    padding: const EdgeInsets.only(top: 105),
                    child: SizedBox(
                      height: 160,
                      child: CustomPaint(
                        painter: TiltPainter(
                          angle: _animation.value,
                          isAlert: widget.isAlert,
                          isDark: isDark,
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: isDark ? Colors.white60 : Colors.black45,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Critical threshold: > 45°',
                    style: TextStyle(
                      color: isDark ? Colors.white60 : Colors.black45,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class TiltPainter extends CustomPainter {
  final double angle;
  final bool isAlert;
  final bool isDark;

  TiltPainter({required this.angle, required this.isAlert, this.isDark = true});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Draw horizon line
    final horizonPaint = Paint()
      ..color = isDark ? Colors.grey[700]! : Colors.grey[400]!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset(0, center.dy),
      Offset(size.width, center.dy),
      horizonPaint,
    );

    // Cap radius so circle always fits inside the canvas height
    final bubbleRadius = math.min(size.width / 3, size.height / 2 - 20);
    final bubblePaint = Paint()
      ..color = isDark ? Colors.grey[800]! : Colors.grey[300]!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawCircle(center, bubbleRadius, bubblePaint);

    // Draw tilt indicator (bubble)
    final tiltRadians = angle * math.pi / 180;
    final bubbleOffset = Offset(
      center.dx + bubbleRadius * 0.6 * math.sin(tiltRadians),
      center.dy - bubbleRadius * 0.6 * math.cos(tiltRadians),
    );

    final indicatorPaint = Paint()
      ..color = isAlert ? Colors.red : Colors.blue
      ..style = PaintingStyle.fill;

    canvas.drawCircle(bubbleOffset, 15, indicatorPaint);

    // Draw motorcycle icon (simplified)
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(tiltRadians);

    final bikePaint = Paint()
      ..color = isAlert ? Colors.red : (isDark ? Colors.white : Colors.black87)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Draw simplified bike shape
    final path = Path();
    path.moveTo(-20, 0);
    path.lineTo(20, 0);
    path.moveTo(0, 0);
    path.lineTo(0, -30);

    canvas.drawPath(path, bikePaint);

    // Draw wheels
    canvas.drawCircle(Offset(-15, 5), 8, bikePaint);
    canvas.drawCircle(Offset(15, 5), 8, bikePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(TiltPainter oldDelegate) {
    return oldDelegate.angle != angle || oldDelegate.isAlert != isAlert || oldDelegate.isDark != isDark;
  }
}
