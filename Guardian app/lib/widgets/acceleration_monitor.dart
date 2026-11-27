import 'package:flutter/material.dart';
import 'dart:math' as math;

class AccelerationMonitor extends StatefulWidget {
  final double value;
  final double threshold;

  const AccelerationMonitor({
    Key? key,
    required this.value,
    this.threshold = 8000.0,
  }) : super(key: key);

  @override
  State<AccelerationMonitor> createState() => _AccelerationMonitorState();
}

class _AccelerationMonitorState extends State<AccelerationMonitor>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  double _peakValue = 0;
  DateTime? _peakTime;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0, end: widget.value)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
    _updatePeak(widget.value);
  }

  @override
  void didUpdateWidget(AccelerationMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _animation = Tween<double>(
        begin: _animation.value,
        end: widget.value,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
      _controller.forward(from: 0);
      _updatePeak(widget.value);
    }
  }

  void _updatePeak(double value) {
    final now = DateTime.now();

    // Reset peak if more than 10 seconds old
    if (_peakTime != null && now.difference(_peakTime!).inSeconds > 10) {
      _peakValue = value;
      _peakTime = now;
    } else if (value > _peakValue) {
      _peakValue = value;
      _peakTime = now;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _getColor(double value) {
    if (value < widget.threshold * 0.3) return Colors.green;
    if (value < widget.threshold * 0.6) return Colors.amber;
    if (value < widget.threshold) return Colors.orange;
    return Colors.red;
  }

  String _getStatus(double value) {
    if (value >= widget.threshold) return 'CRASH DETECTED!';
    if (value >= widget.threshold * 0.8) return 'CRITICAL';
    if (value >= widget.threshold * 0.6) return 'WARNING';
    return 'NORMAL';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        final isCrash = _animation.value >= widget.threshold;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isCrash
                  ? [Colors.red.withOpacity(0.3), Colors.red.withOpacity(0.1)]
                  : isDark
                      ? [Colors.grey[900]!, Colors.grey[850]!]
                      : [Colors.grey[100]!, Colors.white],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _getColor(_animation.value).withOpacity(0.5),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: _getColor(_animation.value).withOpacity(0.3),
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
                    'Acceleration Monitor',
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
                      color: _getColor(_animation.value).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getColor(_animation.value),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      _getStatus(_animation.value),
                      style: TextStyle(
                        color: _getColor(_animation.value),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // Current and Peak Values
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Current',
                          style: TextStyle(
                            color: isDark ? Colors.white60 : Colors.black45,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${_animation.value.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: _getColor(_animation.value),
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'm/s²',
                          style: TextStyle(
                            color: isDark ? Colors.white60 : Colors.black45,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Peak (10s)',
                          style: TextStyle(
                            color: isDark ? Colors.white60 : Colors.black45,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${_peakValue.toStringAsFixed(0)}',
                          style: TextStyle(
                            color: _getColor(_peakValue),
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'm/s²',
                          style: TextStyle(
                            color: isDark ? Colors.white60 : Colors.black45,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),

              // Visual gauge
              SizedBox(
                height: 120,
                child: CustomPaint(
                  painter: AccelerationGaugePainter(
                    currentValue: _animation.value,
                    peakValue: _peakValue,
                    threshold: widget.threshold,
                    maxValue: 10000.0,
                    isDark: isDark,
                  ),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 15),

              // Scale indicators
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0',
                    style: TextStyle(color: isDark ? Colors.white60 : Colors.black45, fontSize: 12),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.withOpacity(0.5)),
                    ),
                    child: Text(
                      'Crash Threshold: ${widget.threshold.toStringAsFixed(0)}',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    '10k',
                    style: TextStyle(color: isDark ? Colors.white60 : Colors.black45, fontSize: 12),
                  ),
                ],
              ),

              if (isCrash) ...[
                const SizedBox(height: 15),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: Colors.red, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'CRASH OCCURRED! Emergency services will be contacted.',
                          style: TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class AccelerationGaugePainter extends CustomPainter {
  final double currentValue;
  final double peakValue;
  final double threshold;
  final double maxValue;
  final bool isDark;

  AccelerationGaugePainter({
    required this.currentValue,
    required this.peakValue,
    required this.threshold,
    required this.maxValue,
    this.isDark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw background
    final backgroundPaint = Paint()
      ..color = isDark ? Colors.grey[800]! : Colors.grey[200]!
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Radius.circular(10),
      ),
      backgroundPaint,
    );

    // Draw threshold line
    final thresholdX = (threshold / maxValue) * size.width;
    final thresholdPaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawLine(
      Offset(thresholdX, 0),
      Offset(thresholdX, size.height),
      thresholdPaint,
    );

    // Draw warning zones
    final warningX = (threshold * 0.6 / maxValue) * size.width;
    final warningPaint = Paint()
      ..color = Colors.orange.withOpacity(0.3)
      ..style = PaintingStyle.fill;

    canvas.drawRect(
      Rect.fromLTWH(warningX, 0, thresholdX - warningX, size.height),
      warningPaint,
    );

    // Draw current value bar with gradient
    final currentWidth =
        math.min((currentValue / maxValue) * size.width, size.width);
    final currentColor = _getColor(currentValue);

    final currentPaint = Paint()
      ..shader = LinearGradient(
        colors: [currentColor.withOpacity(0.5), currentColor],
      ).createShader(Rect.fromLTWH(0, 0, currentWidth, size.height));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, size.height * 0.25, currentWidth, size.height * 0.5),
        Radius.circular(8),
      ),
      currentPaint,
    );

    // Draw peak marker
    final peakX = math.min((peakValue / maxValue) * size.width, size.width);
    final peakPaint = Paint()
      ..color = isDark ? Colors.white : Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawLine(
      Offset(peakX, 0),
      Offset(peakX, size.height),
      peakPaint,
    );

    // Draw peak triangle
    final peakPath = Path();
    peakPath.moveTo(peakX, 0);
    peakPath.lineTo(peakX - 6, 12);
    peakPath.lineTo(peakX + 6, 12);
    peakPath.close();

    final peakFillPaint = Paint()
      ..color = isDark ? Colors.white : Colors.black87
      ..style = PaintingStyle.fill;

    canvas.drawPath(peakPath, peakFillPaint);
  }

  Color _getColor(double value) {
    if (value < threshold * 0.3) return Colors.green;
    if (value < threshold * 0.6) return Colors.amber;
    if (value < threshold) return Colors.orange;
    return Colors.red;
  }

  @override
  bool shouldRepaint(AccelerationGaugePainter oldDelegate) {
    return oldDelegate.currentValue != currentValue ||
        oldDelegate.peakValue != peakValue ||
        oldDelegate.isDark != isDark;
  }
}
