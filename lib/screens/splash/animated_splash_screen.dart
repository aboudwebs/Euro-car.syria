import 'dart:ui';

import 'package:flutter/material.dart';

class EuroSplashScreen extends StatefulWidget {
  final VoidCallback onFinished;
  final Duration duration;

  const EuroSplashScreen({
    super.key,
    required this.onFinished,
    this.duration = const Duration(seconds: 5),
  });

  @override
  State<EuroSplashScreen> createState() => _EuroSplashScreenState();
}

class _EuroSplashScreenState extends State<EuroSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _bgGlow;
  late final Animation<double> _swooshProgress;
  late final Animation<double> _eOpacity;
  late final Animation<double> _eScale;
  late final Animation<double> _sheenProgress;
  late final Animation<double> _textOpacity;
  late final Animation<double> _textSlide;
  late final Animation<double> _fadeOut;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _bgGlow = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
    );

    _swooshProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.05, 0.42, curve: Curves.easeInOutCubic),
    );

    _eOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.22, 0.48, curve: Curves.easeOut),
    );

    _eScale = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.22, 0.55, curve: Curves.easeOutCubic),
      ),
    );

    _sheenProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.48, 0.74, curve: Curves.easeInOut),
    );

    _textOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.72, curve: Curves.easeOut),
    );

    _textSlide = Tween<double>(begin: 14.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.45, 0.75, curve: Curves.easeOutCubic),
      ),
    );

    _fadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.88, 1.0, curve: Curves.easeIn),
      ),
    );

    _controller.addStatusListener((AnimationStatus status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onFinished();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF040A18),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) {
          return Opacity(
            opacity: _fadeOut.value,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.55, -0.55),
                      radius: 1.25,
                      colors: <Color>[
                        Color.fromRGBO(22, 42, 88, 0.75 * _bgGlow.value),
                        const Color(0xFF071128),
                        const Color(0xFF030712),
                      ],
                      stops: const <double>[0.0, 0.55, 1.0],
                    ),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 240,
                        height: 155,
                        child: CustomPaint(
                          painter: _EuroLogoPainter(
                            swooshProgress: _swooshProgress.value,
                            eOpacity: _eOpacity.value,
                            eScale: _eScale.value,
                            sheenProgress: _sheenProgress.value,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Transform.translate(
                        offset: Offset(0, _textSlide.value),
                        child: Opacity(
                          opacity: _textOpacity.value,
                          child: ShaderMask(
                            shaderCallback: (Rect bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFFFFFFFF),
                                Color(0xFFD5DCE6),
                              ],
                            ).createShader(bounds),
                            child: Text(
                              'EURO',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w600,
                                letterSpacing:
                                    lerpDouble(18.0, 13.0, _textOpacity.value),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EuroLogoPainter extends CustomPainter {
  final double swooshProgress;
  final double eOpacity;
  final double eScale;
  final double sheenProgress;

  _EuroLogoPainter({
    required this.swooshProgress,
    required this.eOpacity,
    required this.eScale,
    required this.sheenProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double sx = size.width / 240.0;
    final double sy = size.height / 155.0;

    canvas.save();
    canvas.scale(sx, sy);

    if (swooshProgress > 0) {
      final Path swooshPath = Path()
        ..moveTo(48, 78)
        ..cubicTo(6, 108, 22, 146, 98, 138)
        ..cubicTo(174, 130, 232, 88, 212, 54)
        ..cubicTo(205, 42, 194, 38, 184, 37);

      final List<PathMetric> metrics = swooshPath.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final PathMetric metric = metrics.first;
        final Path extracted = metric.extractPath(0, metric.length * swooshProgress);

        final Paint swooshPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10.5
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: <Color>[
              Color(0xFFF6CE72),
              Color(0xFFDF9F2F),
              Color(0xFFB87B18),
              Color(0xFFF2C25B),
            ],
          ).createShader(const Rect.fromLTWH(10, 35, 220, 110));

        canvas.drawPath(extracted, swooshPaint);
      }
    }

    if (eOpacity > 0) {
      canvas.save();
      canvas.translate(120, 72);
      canvas.scale(eScale);
      canvas.translate(-120, -72);

      final Path ePath = Path()
        ..moveTo(192, 18)
        ..lineTo(116, 18)
        ..cubicTo(86, 18, 69, 32, 60, 56)
        ..lineTo(44, 96)
        ..cubicTo(36, 116, 48, 128, 76, 128)
        ..lineTo(148, 128)
        ..lineTo(158, 105)
        ..lineTo(86, 105)
        ..cubicTo(74, 105, 70, 100, 74, 90)
        ..lineTo(78, 80)
        ..lineTo(156, 80)
        ..lineTo(166, 58)
        ..lineTo(87, 58)
        ..lineTo(90, 50)
        ..cubicTo(94, 41, 103, 38, 116, 38)
        ..lineTo(182, 38)
        ..close();

      final Paint ePaint = Paint()
        ..style = PaintingStyle.fill
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.fromRGBO(255, 255, 255, eOpacity),
            Color.fromRGBO(226, 232, 240, eOpacity),
            Color.fromRGBO(186, 195, 208, eOpacity),
          ],
        ).createShader(const Rect.fromLTWH(40, 18, 155, 112));

      canvas.drawPath(ePath, ePaint);

      if (sheenProgress > 0 && sheenProgress < 1) {
        canvas.save();
        canvas.clipPath(ePath);

        final double sheenX = lerpDouble(-40.0, 240.0, sheenProgress)!;
        final Paint sheenPaint = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color.fromRGBO(255, 255, 255, 0.0),
              Color.fromRGBO(255, 255, 255, 0.45),
              Color.fromRGBO(255, 255, 255, 0.0),
            ],
            stops: <double>[0.25, 0.5, 0.75],
          ).createShader(Rect.fromLTWH(sheenX, 0, 70, 145));

        canvas.drawRect(const Rect.fromLTWH(35, 10, 165, 125), sheenPaint);
        canvas.restore();
      }

      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EuroLogoPainter oldDelegate) {
    return oldDelegate.swooshProgress != swooshProgress ||
        oldDelegate.eOpacity != eOpacity ||
        oldDelegate.eScale != eScale ||
        oldDelegate.sheenProgress != sheenProgress;
  }
}
