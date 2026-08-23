import 'dart:io';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/services/overlay_renderer.dart';

/// A draggable thing sitting on the canvas — the text layer or a placed image.
///
/// Position is normalised (0–1 of the canvas), which is the same space the
/// renderer uses, so where you drop it in the preview is exactly where it
/// burns in at export.
class OverlayLayer extends StatelessWidget {
  const OverlayLayer({
    super.key,
    required this.x,
    required this.y,
    required this.canvasSize,
    required this.onMove,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final double x;
  final double y;
  final Size canvasSize;

  /// Receives the new normalised position.
  final void Function(double x, double y) onMove;

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: x * canvasSize.width,
    top: y * canvasSize.height,
    child: FractionalTranslation(
      translation: const Offset(-0.5, -0.5),
      child: GestureDetector(
        onTap: onTap,
        onPanStart: (_) => onTap(),
        onPanUpdate: (details) {
          if (canvasSize.width == 0 || canvasSize.height == 0) return;
          onMove(
            (x + details.delta.dx / canvasSize.width).clamp(0.04, 0.96),
            (y + details.delta.dy / canvasSize.height).clamp(0.04, 0.96),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              // Only the layer you are working on shows its bounds, and
              // the marks never reach the export.
              color: selected ? AppColors.selection : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// The text layer as the export will draw it, scaled down to preview size.
class OverlayTextView extends StatelessWidget {
  const OverlayTextView({
    super.key,
    required this.text,
    required this.canvasWidth,
    required this.scale,
  });

  final String text;
  final double canvasWidth;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final painter = OverlayRenderer.textPainterFor(
      text,
      canvasWidth: canvasWidth,
      scale: scale,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: canvasWidth * 0.86),
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 4,
        style: painter.text!.style,
      ),
    );
  }
}

/// A placed image, sized as a fraction of the canvas width.
class OverlayImageView extends StatelessWidget {
  const OverlayImageView({
    super.key,
    required this.path,
    required this.canvasWidth,
    required this.scale,
  });

  final String path;
  final double canvasWidth;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    if (!file.existsSync()) return const SizedBox.shrink();
    return Image.file(
      file,
      width: canvasWidth * scale,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
