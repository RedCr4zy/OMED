import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/colors.dart';

class OmedBackground extends StatefulWidget {
  final Widget child;
  final bool animated;
  final bool live;

  const OmedBackground({
    super.key,
    required this.child,
    this.animated = true,
    this.live = false,
  });

  @override
  State<OmedBackground> createState() => _OmedBackgroundState();
}

class _OmedBackgroundState extends State<OmedBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );

  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant OmedBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final shouldAnimate =
        widget.animated &&
        !MediaQuery.of(context).disableAnimations &&
        TickerMode.valuesOf(context).enabled;
    if (shouldAnimate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!shouldAnimate && _controller.isAnimating) {
      _controller.stop();
    }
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
        // Fond principal
        const ColoredBox(color: AppColors.background),

        // Dégradé général, placé sous les halos afin qu'ils restent visibles.
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.background,
                  AppColors.secondarySurface,
                  AppColors.background,
                ],
                stops: [0.0, 0.6, 1.0],
              ),
            ),
          ),
        ),

        // Halos lumineux de la palette de l'application.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(1.0, -0.7),
                radius: 1.2,
                colors: [AppColors.secondaryGlow, Colors.transparent],
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-1.0, 0.3),
                radius: 1.2,
                colors: [AppColors.primaryGlow, Colors.transparent],
              ),
            ),
          ),
        ),

        // Onde sonore
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return CustomPaint(
                    painter: OmedWavePainter(
                      progress: _controller.value,
                      live: widget.live,
                    ),
                  );
                },
              ),
            ),
          ),
        ),

        // Contenu de l'application
        widget.child,
      ],
    );
  }
}

class OmedWavePainter extends CustomPainter {
  final double progress;
  final bool live;

  OmedWavePainter({required this.progress, required this.live});

  @override
  void paint(Canvas canvas, Size size) {
    const count = 35;

    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.012;

    final centerY = size.height * 0.5;

    for (int i = 0; i < count; i++) {
      final x = size.width * (i + 0.5) / count;

      final wave = math.sin(i * 1.87).abs();

      final animation = math.sin(progress * math.pi * 2 + i * 0.5).abs();

      final height = size.height * (0.025 + wave * 0.12 + animation * 0.035);

      paint.color = i % 7 == 0
          ? AppColors.waveAccent
          : AppColors.waveLine;

      if (live) {
        paint.color = paint.color.withValues(alpha: 0.65);
      }

      canvas.drawLine(
        Offset(x, centerY - height / 2),
        Offset(x, centerY + height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant OmedWavePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.live != live;
  }
}
