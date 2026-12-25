import 'package:flutter/material.dart';

/// Shared glossy dark-studio surface styling for v2.5.1 layered depth.
const Color kGlossyCardTop = Color(0xFF192030);
const Color kGlossyCardBottom = Color(0xFF10141E);
const Color kGlossyAccent = Color(0xFF00C2FF);

BoxDecoration glossyCardDecoration({
  double radius = 18,
  Color topColor = kGlossyCardTop,
  Color bottomColor = kGlossyCardBottom,
  Color? borderColor,
  double borderWidth = 1.0,
  Color? glowColor,
  double glowAlpha = 0.0,
  double glowBlur = 16,
  double shadowAlpha = 0.45,
  double shadowBlur = 18,
  Offset shadowOffset = const Offset(0, 7),
}) {
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [topColor, bottomColor],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: borderColor ?? Colors.white.withValues(alpha: 0.11),
      width: borderWidth,
    ),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: shadowAlpha),
        blurRadius: shadowBlur,
        offset: shadowOffset,
      ),
      if (glowColor != null && glowAlpha > 0)
        BoxShadow(
          color: glowColor.withValues(alpha: glowAlpha),
          blurRadius: glowBlur,
          offset: const Offset(0, 3),
        ),
    ],
  );
}

/// Optional thin specular top-edge sheen wrapper for flagship cards.
class GlossyCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color topColor;
  final Color bottomColor;
  final Color? borderColor;
  final Color? glowColor;
  final double glowAlpha;

  const GlossyCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 18,
    this.topColor = kGlossyCardTop,
    this.bottomColor = kGlossyCardBottom,
    this.borderColor,
    this.glowColor,
    this.glowAlpha = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: glossyCardDecoration(
        radius: radius,
        topColor: topColor,
        bottomColor: bottomColor,
        borderColor: borderColor,
        glowColor: glowColor,
        glowAlpha: glowAlpha,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: radius * 0.65,
            right: radius * 0.65,
            height: 1.0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.0),
                      Colors.white.withValues(alpha: 0.16),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}
