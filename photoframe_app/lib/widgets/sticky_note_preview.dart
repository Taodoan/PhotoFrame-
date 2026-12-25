import 'package:flutter/material.dart';
import '../utils/sticky_note_renderer.dart';

/// Pixel-exact 240×240 live preview matching `renderStickyNoteJpeg240`.
class StickyNotePreview extends StatelessWidget {
  final String message;
  final StickyNoteTheme theme;
  final String footer;
  final String placeholder;
  final double size;

  const StickyNotePreview({
    super.key,
    required this.message,
    required this.theme,
    required this.footer,
    this.placeholder = '',
    this.size = 168,
  });

  @override
  Widget build(BuildContext context) {
    final st = stickyNoteStyleFor(theme);
    final trimmed = message.trim();
    final isEmpty = trimmed.isEmpty;
    final displayMsg = isEmpty ? placeholder : trimmed;
    final layout = resolveStickyNoteLayout(displayMsg, st);
    final effectiveFooter = footer.trim();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: (st.dark ? const Color(0xFF00C2FF) : Colors.black)
                .withValues(alpha: st.dark ? 0.22 : 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 240,
          height: 240,
          child: ColoredBox(
            color: st.dark ? const Color(0xFF04060A) : const Color(0xFF141824),
            child: Stack(
              children: [
                // Card body matching Rect.fromLTWH(10, 14, 220, 214), radius 16
                Positioned(
                  left: 10,
                  top: 14,
                  width: 220,
                  height: 214,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [st.bgTop, st.bgBottom],
                      ),
                      border: Border.all(color: st.border, width: 2.0),
                    ),
                  ),
                ),
                // Decorative top tape strip matching Rect.fromLTWH(86, 6, 68, 16), radius 4
                Positioned(
                  left: 86,
                  top: 6,
                  width: 68,
                  height: 16,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: st.tape,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                // Auto-scaled centered bold text matching resolveStickyNoteLayout exactly
                Positioned(
                  left: 24,
                  top: layout.textY,
                  width: 192,
                  child: Opacity(
                    opacity: isEmpty ? 0.48 : 1.0,
                    child: Text(
                      displayMsg,
                      textAlign: TextAlign.center,
                      maxLines: 8,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: st.text,
                        fontSize: layout.fontSize,
                        fontWeight: FontWeight.w700,
                        height: 1.28,
                      ),
                    ),
                  ),
                ),
                // Footer timestamp matching offset y = 200
                if (effectiveFooter.isNotEmpty)
                  Positioned(
                    left: 24,
                    top: 200,
                    width: 192,
                    child: Text(
                      effectiveFooter,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: st.footerText,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
