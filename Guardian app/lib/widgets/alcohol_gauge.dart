import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../models/sensor_data.dart';

class AlcoholGauge extends StatefulWidget {
  final int value;
  final AlcoholStatus status;

  const AlcoholGauge({
    Key? key,
    required this.value,
    required this.status,
  }) : super(key: key);

  @override
  State<AlcoholGauge> createState() => _AlcoholGaugeState();
}

class _AlcoholGaugeState extends State<AlcoholGauge>
    with TickerProviderStateMixin {
  // Intro "sweep" controller: 0 → max → actual
  late AnimationController _introController;
  late Animation<double> _introAnimation;

  // Live update controller: smoothly animates between real values
  late AnimationController _liveController;
  late Animation<double> _liveAnimation;

  bool _introComplete = false;
  double _currentValue = 0;

  static const double _maxValue = 1000.0;

  @override
  void initState() {
    super.initState();

    // --- Live controller (used after intro finishes) ---
    _liveController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _liveAnimation = Tween<double>(begin: 0, end: widget.value.toDouble())
        .animate(CurvedAnimation(parent: _liveController, curve: Curves.easeOut));

    // --- Intro sweep: 0 → max → actual value ---
    _introController = AnimationController(
      duration: const Duration(milliseconds: 1100),
      vsync: this,
    );

    _introAnimation = TweenSequence<double>([
      // Phase 1 (0 → max): 55% of time = ~605ms
      TweenSequenceItem(
        tween: Tween<double>(begin: 0, end: _maxValue)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 55,
      ),
      // Phase 2 (max → actual): 45% of time = ~495ms
      TweenSequenceItem(
        tween: Tween<double>(begin: _maxValue, end: widget.value.toDouble())
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
    ]).animate(_introController);

    _introController.forward().then((_) {
      if (mounted) {
        setState(() {
          _introComplete = true;
          _currentValue = widget.value.toDouble();
        });
      }
    });
  }

  @override
  void didUpdateWidget(AlcoholGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _introComplete) {
      _liveAnimation = Tween<double>(
        begin: _currentValue,
        end: widget.value.toDouble(),
      ).animate(CurvedAnimation(parent: _liveController, curve: Curves.easeOut));
      _liveController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    _liveController.dispose();
    super.dispose();
  }

  Color _getStatusColor() {
    switch (widget.status) {
      case AlcoholStatus.safe:
        return Colors.green;
      case AlcoholStatus.warning:
        return Colors.amber;
      case AlcoholStatus.danger:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // During startup, use intro sweep animation; afterwards use live animation
    final Animation<double> activeAnimation =
        _introComplete ? _liveAnimation : _introAnimation;
    return AnimatedBuilder(
      animation: activeAnimation,
      builder: (context, child) {
        _currentValue = activeAnimation.value;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.status == AlcoholStatus.danger
                  ? [Colors.red.withOpacity(0.3), Colors.red.withOpacity(0.1)]
                  : isDark
                      ? [Colors.grey[900]!, Colors.grey[850]!]
                      : [Colors.grey[100]!, Colors.white],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _getStatusColor().withOpacity(0.5),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: _getStatusColor().withOpacity(0.3),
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
                    'Alcohol Monitor',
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
                      color: _getStatusColor().withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getStatusColor(),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      _getStatusText(),
                      style: TextStyle(
                        color: _getStatusColor(),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),
              Center(
                child: Column(
                  children: [
                    Text(
                      'Current Level',
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black45,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_currentValue.toInt()}',
                      style: TextStyle(
                        color: _getStatusColor(),
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'ppm',
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black45,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                height: 140,
                child: CustomPaint(
                  painter: GaugePainter(
                    value: _currentValue,
                    maxValue: 1000,
                    color: _getStatusColor(),
                    isDark: isDark,
                  ),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Expanded(child: _buildThresholdLabel('Safe', Colors.green, '< 300', isDark, CrossAxisAlignment.start)),
                  Expanded(child: _buildThresholdLabel('Warning', Colors.amber, '300-800', isDark, CrossAxisAlignment.center)),
                  Expanded(child: _buildThresholdLabel('Danger', Colors.red, '> 800', isDark, CrossAxisAlignment.end)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThresholdLabel(String label, Color color, String range, bool isDark, [CrossAxisAlignment align = CrossAxisAlignment.center]) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: isDark ? Colors.white70 : Colors.black54,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          range,
          style: TextStyle(
            color: isDark ? Colors.white38 : Colors.black38,
            fontSize: 9,
          ),
        ),
      ],
    );
  }

  String _getStatusText() {
    switch (widget.status) {
      case AlcoholStatus.safe:
        return 'SAFE';
      case AlcoholStatus.warning:
        return 'WARNING';
      case AlcoholStatus.danger:
        return 'DANGER';
    }
  }
}

class GaugePainter extends CustomPainter {
  final double value;
  final double maxValue;
  final Color color;
  final bool isDark;

  GaugePainter({
    required this.value,
    required this.maxValue,
    required this.color,
    this.isDark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height);
    final radius = size.width / 2 - 10;

    // Draw background arc
    final backgroundPaint = Paint()
      ..color = isDark ? Colors.grey[800]! : Colors.grey[300]!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi,
      math.pi,
      false,
      backgroundPaint,
    );

    // Draw color zones
    _drawColorZone(canvas, center, radius, 0, 300, Colors.green, maxValue);
    _drawColorZone(canvas, center, radius, 300, 800, Colors.amber, maxValue);
    _drawColorZone(canvas, center, radius, 800, 1000, Colors.red, maxValue);

    // Draw value arc
    final valuePaint = Paint()
      ..shader = LinearGradient(
        colors: [color.withOpacity(0.5), color],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round;

    final sweepAngle = (value / maxValue) * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi,
      sweepAngle,
      false,
      valuePaint,
    );

    // Draw needle
    final needleAngle = math.pi + sweepAngle;
    final needleEnd = Offset(
      center.dx + radius * 0.8 * math.cos(needleAngle),
      center.dy + radius * 0.8 * math.sin(needleAngle),
    );

    final needlePaint = Paint()
      ..color = isDark ? Colors.white : Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(center, needleEnd, needlePaint);

    // Draw center circle
    final centerPaint = Paint()..color = color;
    canvas.drawCircle(center, 8, centerPaint);
  }

  void _drawColorZone(Canvas canvas, Offset center, double radius, double start,
      double end, Color color, double max) {
    final paint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;

    final startAngle = math.pi + (start / max) * math.pi;
    final sweepAngle = ((end - start) / max) * math.pi;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 15),
      startAngle,
      sweepAngle,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(GaugePainter oldDelegate) {
    return oldDelegate.value != value || oldDelegate.color != color || oldDelegate.isDark != isDark;
  }
}
