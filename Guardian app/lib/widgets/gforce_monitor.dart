import 'package:flutter/material.dart';

class GForceMonitor extends StatefulWidget {
  final double value;
  final double threshold;

  const GForceMonitor({
    Key? key,
    required this.value,
    this.threshold = 2.5,
  }) : super(key: key);

  @override
  State<GForceMonitor> createState() => _GForceMonitorState();
}

class _GForceMonitorState extends State<GForceMonitor>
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
  void didUpdateWidget(GForceMonitor oldWidget) {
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
    if (value < widget.threshold * 0.5) return Colors.green;
    if (value < widget.threshold) return Colors.amber;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.grey[900],
            borderRadius: BorderRadius.circular(20),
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
              Text(
                'G-Force Monitor',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Current',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${_animation.value.toStringAsFixed(2)}G',
                          style: TextStyle(
                            color: _getColor(_animation.value),
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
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
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${_peakValue.toStringAsFixed(2)}G',
                          style: TextStyle(
                            color: _getColor(_peakValue),
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Bar chart
              SizedBox(
                height: 100,
                child: CustomPaint(
                  painter: BarChartPainter(
                    currentValue: _animation.value,
                    peakValue: _peakValue,
                    threshold: widget.threshold,
                    maxValue: 5.0,
                  ),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0G',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  Text(
                    'Threshold: ${widget.threshold}G',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                  Text(
                    '5G',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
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

class BarChartPainter extends CustomPainter {
  final double currentValue;
  final double peakValue;
  final double threshold;
  final double maxValue;

  BarChartPainter({
    required this.currentValue,
    required this.peakValue,
    required this.threshold,
    required this.maxValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw background
    final backgroundPaint = Paint()
      ..color = Colors.grey[800]!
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
      ..color = Colors.orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeDashArray = [5, 5];

    canvas.drawLine(
      Offset(thresholdX, 0),
      Offset(thresholdX, size.height),
      thresholdPaint,
    );

    // Draw current value bar
    final currentWidth = (currentValue / maxValue) * size.width;
    final currentColor = _getColor(currentValue);

    final currentPaint = Paint()
      ..shader = LinearGradient(
        colors: [currentColor.withOpacity(0.5), currentColor],
      ).createShader(Rect.fromLTWH(0, 0, currentWidth, size.height));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, size.height * 0.3, currentWidth, size.height * 0.4),
        Radius.circular(5),
      ),
      currentPaint,
    );

    // Draw peak marker
    final peakX = (peakValue / maxValue) * size.width;
    final peakPaint = Paint()
      ..color = Colors.white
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
    peakPath.lineTo(peakX - 5, 10);
    peakPath.lineTo(peakX + 5, 10);
    peakPath.close();

    final peakFillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    canvas.drawPath(peakPath, peakFillPaint);
  }

  Color _getColor(double value) {
    if (value < threshold * 0.5) return Colors.green;
    if (value < threshold) return Colors.amber;
    return Colors.red;
  }

  @override
  bool shouldRepaint(BarChartPainter oldDelegate) {
    return oldDelegate.currentValue != currentValue ||
        oldDelegate.peakValue != peakValue;
  }
}

extension on Paint {
  set strokeDashArray(List<double> dashArray) {
    // Note: Flutter doesn't support dashed lines natively in Paint
    // This is a placeholder for the API
  }
}
