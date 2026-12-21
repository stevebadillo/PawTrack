import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SplashScreen extends StatefulWidget {
  final Widget child;

  const SplashScreen({super.key, required this.child});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logo;
  bool _showDestination = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )
      ..addListener(() {
        if (!_showDestination && _controller.value >= .82) {
          setState(() => _showDestination = true);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _finished = true);
        }
      });
    _logo = CurvedAnimation(
      parent: _controller,
      curve: const Interval(.32, .45, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_showDestination)
          IgnorePointer(ignoring: !_finished, child: widget.child),
        if (!_finished)
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Color(0xFF21498F),
              statusBarIconBrightness: Brightness.light,
              systemNavigationBarIconBrightness: Brightness.light,
            ),
            child: AnimatedBuilder(
              animation: _controller,
              child: _buildSplash(),
              builder: (context, child) {
                final fold = Curves.easeInOutCubic.transform(
                  ((_controller.value - .82) / .18).clamp(0.0, 1.0),
                );
                return Transform(
                  alignment: Alignment.centerRight,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .001)
                    ..rotateY(-math.pi / 2 * fold),
                  child: child,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSplash() {
    return Scaffold(
      backgroundColor: const Color(0xFF21498F),
      body: SizedBox.expand(
        child: CustomPaint(
          painter: _SplashBackground(_controller),
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Opacity(
                  opacity: (1 - _logo.value).clamp(0.0, 1.0),
                  child: Stack(
                    children: List.generate(4, (index) {
                      final progress =
                          ((_controller.value - index * .07) / .06)
                              .clamp(0.0, 1.0);
                      return Align(
                        alignment:
                            Alignment(-.65 + index * .4, .35 - index * .25),
                        child: Transform.scale(
                          scale: Curves.easeOutBack.transform(progress),
                          child: const Icon(Icons.pets,
                              color: Colors.white, size: 46),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final exit =
                      ((_controller.value - .65) / .12).clamp(0.0, 1.0);
                  return Opacity(
                    opacity: (_logo.value * (1 - exit)).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: .88 + .12 * _logo.value,
                      child: child,
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FractionallySizedBox(
                      widthFactor: .72,
                      child:
                          Image.asset('assets/images/pawtrack_intro_logo.png'),
                    ),
                    const SizedBox(height: 24),
                    _PawTrail(animation: _controller),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PawTrail extends StatelessWidget {
  final Animation<double> animation;

  const _PawTrail({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(9, (index) {
          final progress = ((animation.value - .32 - index * .03) / .035)
              .clamp(0.0, 1.0);
          return Padding(
            padding: EdgeInsets.only(
                top: index.isEven ? 12 : 0, left: 5, right: 5),
            child: Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: Curves.easeOut.transform(progress),
                child: const Icon(Icons.pets, color: Colors.white, size: 15),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _SplashBackground extends CustomPainter {
  final Animation<double> animation;

  _SplashBackground(this.animation) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value;
    final wave = math.sin(t * math.pi * 4) * .025;
    final close = Curves.easeInOut.transform(((t - .62) / .20).clamp(0.0, 1.0));
    final topWidth = .36 + wave * (1 - close) + 1.64 * close;
    final topHeight = .14 + wave * .5 * (1 - close) + 1.86 * close;
    final bottomWidth = .36 - wave * (1 - close) + 1.64 * close;
    final bottomHeight = .14 - wave * .5 * (1 - close) + 1.86 * close;
    final paint = Paint()..color = const Color(0xFFF7F8FC);
    final top = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * topWidth, 0)
      ..cubicTo(
          size.width * topWidth * .85,
          size.height * topHeight * .45,
          size.width * .08,
          size.height * topHeight * .55,
          0,
          size.height * topHeight)
      ..close();
    final bottom = Path()
      ..moveTo(size.width, size.height)
      ..lineTo(size.width * (1 - bottomWidth), size.height)
      ..cubicTo(
          size.width * (1 - bottomWidth * .85),
          size.height * (1 - bottomHeight * .45),
          size.width * .92,
          size.height * (1 - bottomHeight * .55),
          size.width,
          size.height * (1 - bottomHeight))
      ..close();
    canvas.drawPath(top, paint);
    canvas.drawPath(bottom, paint);
  }

  @override
  bool shouldRepaint(covariant _SplashBackground oldDelegate) =>
      oldDelegate.animation != animation;
}
