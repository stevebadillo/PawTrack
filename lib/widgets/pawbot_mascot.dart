import 'dart:math' as math;

import 'package:flutter/material.dart';

enum PawBotMood { idle, thinking, listening, error }

/// Mascota animada de PawBot con parpadeo, flotación suave, orejas móviles
/// al pensar y ondas de pulso al escuchar voz.
class PawBotMascot extends StatefulWidget {
  final double size;
  final PawBotMood mood;
  final bool showStatusDot;

  const PawBotMascot({
    super.key,
    this.size = 44,
    this.mood = PawBotMood.idle,
    this.showStatusDot = false,
  });

  @override
  State<PawBotMascot> createState() => _PawBotMascotState();
}

class _PawBotMascotState extends State<PawBotMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final bob = math.sin(t * math.pi * 2) * (widget.mood == PawBotMood.thinking ? 1.8 : 1.0);
          final tilt = widget.mood == PawBotMood.thinking
              ? math.sin(t * math.pi * 4) * 0.06
              : math.sin(t * math.pi * 2) * 0.025;

          // Parpadeo breve hacia el final de cada ciclo.
          final blinkPhase = (t - 0.86) / 0.08;
          final eyeOpenness = (blinkPhase >= 0 && blinkPhase <= 1)
              ? (1.0 - math.sin(blinkPhase * math.pi)).clamp(0.1, 1.0)
              : 1.0;

          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (widget.mood == PawBotMood.thinking ||
                  widget.mood == PawBotMood.listening)
                _PulseRing(
                  progress: (t * 2) % 1.0,
                  size: size,
                  color: widget.mood == PawBotMood.listening
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF38BDF8),
                ),
              Transform.translate(
                offset: Offset(0, bob),
                child: Transform.rotate(
                  angle: tilt,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: widget.mood == PawBotMood.error
                            ? const [Color(0xFFDC2626), Color(0xFFEF4444)]
                            : widget.mood == PawBotMood.listening
                                ? const [Color(0xFFB91C1C), Color(0xFFEF4444)]
                                : const [Color(0xFF0D3B73), Color(0xFF1E5BB0)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(size * 0.31),
                      boxShadow: [
                        BoxShadow(
                          color: (widget.mood == PawBotMood.listening
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF0D3B73))
                              .withValues(alpha: 0.24),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: _MascotFacePainter(
                        eyeOpenness: eyeOpenness,
                        mood: widget.mood,
                        wave: t,
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.showStatusDot)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: size * 0.23,
                    height: size * 0.23,
                    decoration: BoxDecoration(
                      color: widget.mood == PawBotMood.listening
                          ? const Color(0xFFEF4444)
                          : widget.mood == PawBotMood.thinking
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF22C55E),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.8),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _PulseRing extends StatelessWidget {
  final double progress;
  final double size;
  final Color color;

  const _PulseRing({
    required this.progress,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scale = 1.0 + progress * 0.42;
    final opacity = (1.0 - progress).clamp(0.0, 1.0) * 0.42;
    return Transform.scale(
      scale: scale,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.31),
          border: Border.all(
            color: color.withValues(alpha: opacity),
            width: 2.2,
          ),
        ),
      ),
    );
  }
}

class _MascotFacePainter extends CustomPainter {
  final double eyeOpenness;
  final PawBotMood mood;
  final double wave;

  const _MascotFacePainter({
    required this.eyeOpenness,
    required this.mood,
    required this.wave,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h * 0.56);

    final earPaint = Paint()..color = const Color(0xFF93C5FD);
    final earWiggle = mood == PawBotMood.thinking
        ? math.sin(wave * math.pi * 6) * 0.14
        : math.sin(wave * math.pi * 2) * 0.04;

    // Orejas caídas simpáticas del cachorro-bot.
    canvas.save();
    canvas.translate(w * 0.22, h * 0.34);
    canvas.rotate(-0.28 + earWiggle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, h * 0.09), width: w * 0.16, height: h * 0.3),
        Radius.circular(w * 0.08),
      ),
      earPaint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.78, h * 0.34);
    canvas.rotate(0.28 - earWiggle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, h * 0.09), width: w * 0.16, height: h * 0.3),
        Radius.circular(w * 0.08),
      ),
      earPaint,
    );
    canvas.restore();

    // Antenita superior luminosa.
    final antennaPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.5, h * 0.25),
      Offset(w * 0.5, h * 0.14),
      antennaPaint,
    );
    final tipColor = mood == PawBotMood.thinking
        ? Color.lerp(
            const Color(0xFF8FE9D6),
            const Color(0xFFFDE047),
            (math.sin(wave * math.pi * 6) + 1) / 2,
          )!
        : const Color(0xFF8FE9D6);
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.12),
      w * 0.06,
      Paint()..color = tipColor,
    );

    // Cabeza blanca redondeada.
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: w * 0.62, height: h * 0.52),
      Radius.circular(w * 0.22),
    );
    canvas.drawRRect(headRect, Paint()..color = Colors.white);

    // Visor oscuro interior estilo robot amigable.
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.51),
        width: w * 0.48,
        height: h * 0.24,
      ),
      Radius.circular(w * 0.11),
    );
    canvas.drawRRect(visorRect, Paint()..color = const Color(0xFF0B2545));

    // Ojos brillantes que parpadean o se mueven al pensar.
    final lookOffset = mood == PawBotMood.thinking
        ? math.sin(wave * math.pi * 4) * w * 0.035
        : 0.0;
    final eyePaint = Paint()
      ..color = mood == PawBotMood.error
          ? const Color(0xFFFCA5A5)
          : const Color(0xFF7CF3DC);
    final eyeHeight = (h * 0.095 * eyeOpenness).clamp(1.6, h * 0.1);
    final eyeWidth = w * 0.085;

    for (final dx in [-w * 0.105, w * 0.105]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(w * 0.5 + dx + lookOffset, h * 0.50),
            width: eyeWidth,
            height: eyeHeight,
          ),
          Radius.circular(eyeWidth * 0.45),
        ),
        eyePaint,
      );
    }

    // Hocico / nariz pequeña.
    final nosePaint = Paint()..color = const Color(0xFF0D3B73);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.69),
        width: w * 0.11,
        height: h * 0.065,
      ),
      nosePaint,
    );

    // Sonrisa sutil.
    final smilePaint = Paint()
      ..color = const Color(0xFF1E5BB0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.032
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.71),
        width: w * 0.18,
        height: h * 0.10,
      ),
      0.2,
      math.pi - 0.4,
      false,
      smilePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _MascotFacePainter oldDelegate) =>
      oldDelegate.eyeOpenness != eyeOpenness ||
      oldDelegate.mood != mood ||
      oldDelegate.wave != wave;
}
