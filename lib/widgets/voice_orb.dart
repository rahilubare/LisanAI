import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/assistant_models.dart';
import '../theme/app_theme.dart';

/// Battery-friendly animated central voice orb.
///
/// Only animates continuously during active states (thinking / loading /
/// listening / speaking). Stays calm & static-lightweight when idle.
class VoiceOrb extends StatefulWidget {
  final AssistantOrbState state;
  final double size;
  final double audioLevel;
  final VoidCallback? onTap;

  const VoiceOrb({
    super.key,
    required this.state,
    this.size = 168,
    this.audioLevel = 0.0,
    this.onTap,
  });

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate =>
      widget.state == AssistantOrbState.thinking ||
      widget.state == AssistantOrbState.loadingModel ||
      widget.state == AssistantOrbState.listening ||
      widget.state == AssistantOrbState.speaking;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VoiceOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldAnimate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!_shouldAnimate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _primaryColor => switch (widget.state) {
        AssistantOrbState.error => AppColors.danger,
        AssistantOrbState.loadingModel => AppColors.warning,
        AssistantOrbState.thinking => AppColors.cyan,
        AssistantOrbState.listening => AppColors.cyanSoft,
        AssistantOrbState.speaking => AppColors.blue,
        AssistantOrbState.idle => AppColors.cyan,
      };

  IconData get _icon => switch (widget.state) {
        AssistantOrbState.error => Icons.error_outline_rounded,
        AssistantOrbState.loadingModel => Icons.memory_rounded,
        AssistantOrbState.thinking => Icons.auto_awesome_rounded,
        AssistantOrbState.listening => Icons.graphic_eq_rounded,
        AssistantOrbState.speaking => Icons.volume_up_rounded,
        AssistantOrbState.idle => Icons.shield_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final accent = _primaryColor;

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final levelBoost = widget.state == AssistantOrbState.listening
              ? widget.audioLevel.clamp(0.0, 1.0) * 0.14
              : 0.0;
          final pulse = _shouldAnimate
              ? 1.0 + 0.06 * math.sin(t * 2 * math.pi) + levelBoost
              : 1.0;

          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer subtle glow ring
                Transform.scale(
                  scale: pulse * (_shouldAnimate ? 1.04 : 1.0),
                  child: Container(
                    width: widget.size * 0.92,
                    height: widget.size * 0.92,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          accent.withValues(alpha: _shouldAnimate ? 0.24 : 0.12),
                          AppColors.blue.withValues(alpha: 0.06),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                // Rotating precision ring when active
                Transform.rotate(
                  angle: t * 2 * math.pi,
                  child: CustomPaint(
                    size: Size.square(widget.size * 0.78),
                    painter: _OrbRingPainter(
                      color: accent,
                      active: _shouldAnimate,
                    ),
                  ),
                ),
                // Core glass sphere
                Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: widget.size * 0.54,
                    height: widget.size * 0.54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.28, -0.32),
                        radius: 0.95,
                        colors: [
                          accent.withValues(alpha: 0.95),
                          AppColors.blue.withValues(alpha: 0.85),
                          const Color(0xFF0A1931),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: _shouldAnimate ? 0.45 : 0.22),
                          blurRadius: _shouldAnimate ? 30 : 18,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Icon(
                      _icon,
                      size: widget.size * 0.21,
                      color: Colors.white.withValues(alpha: 0.95),
                    ),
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

class _OrbRingPainter extends CustomPainter {
  final Color color;
  final bool active;

  _OrbRingPainter({required this.color, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color.withValues(alpha: active ? 0.9 : 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 2.4 : 1.6
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 0.62, false, arcPaint);
    canvas.drawArc(rect, math.pi * 0.52, math.pi * 0.28, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _OrbRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.active != active;
}
