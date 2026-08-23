import 'package:flutter/material.dart';

import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../data/models/edit_layer.dart';
import '../look_filters.dart';
import 'canvas_stage.dart';
import 'overlay_layer.dart';

/// Which placed layer is being worked on.
enum ActiveLayer { none, text, image }

/// The canvas, showing the real frame.
///
/// The preview is the export in miniature: it crops to the chosen ratio the
/// same way the encoder will, applies the same grade, and places every layer
/// in the same normalised space the renderer burns them into. Drag something
/// here and it lands there.
class EditorPreview extends StatelessWidget {
  const EditorPreview({
    super.key,
    required this.ratio,
    required this.look,
    required this.timecode,
    required this.showWatermark,
    required this.showTimecode,
    required this.activeLayer,
    required this.onSelectLayer,
    required this.layout,
    required this.panels,
    required this.overlays,
    required this.onSelectPiece,
    required this.onMoveOverlayPiece,
    this.imagePath,
    this.overlayText,
    this.textX = 0.5,
    this.textY = 0.5,
    this.textScale = 1.0,
    this.overlayImagePath,
    this.imageX = 0.5,
    this.imageY = 0.28,
    this.imageScale = 0.35,
    this.onMoveText,
    this.onMoveImage,
  });

  final String ratio;
  final String look;
  final String timecode;
  final bool showWatermark;
  final bool showTimecode;

  final ActiveLayer activeLayer;
  final ValueChanged<ActiveLayer> onSelectLayer;

  /// How the sources are arranged. Panel zero is the base clip.
  final CanvasLayout layout;
  final List<StagePiece> panels;
  final List<StagePiece> overlays;

  final ValueChanged<String?> onSelectPiece;
  final void Function(String id, double x, double y) onMoveOverlayPiece;

  /// Set for photos — the media itself, not an overlay.
  final String? imagePath;

  final String? overlayText;
  final double textX;
  final double textY;
  final double textScale;

  final String? overlayImagePath;
  final double imageX;
  final double imageY;
  final double imageScale;

  final void Function(double x, double y)? onMoveText;
  final void Function(double x, double y)? onMoveImage;

  @override
  Widget build(BuildContext context) {
    final filter = lookFilter(look);
    Widget stage = CanvasStage(
      layout: layout,
      panels: panels,
      overlays: overlays,
      onSelect: onSelectPiece,
      onMoveOverlay: onMoveOverlayPiece,
    );
    if (filter != null) {
      stage = ColorFiltered(colorFilter: filter, child: stage);
    }

    return AspectRatio(
      aspectRatio: aspectFor(ratio),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final canvas = Size(constraints.maxWidth, constraints.maxHeight);

            return Stack(
              fit: StackFit.expand,
              children: [
                // The composite itself owns its own hit testing, so panels and
                // overlays stay tappable.
                Positioned.fill(child: stage),

                if (overlayImagePath != null && overlayImagePath!.isNotEmpty)
                  OverlayLayer(
                    x: imageX,
                    y: imageY,
                    canvasSize: canvas,
                    selected: activeLayer == ActiveLayer.image,
                    onTap: () => onSelectLayer(ActiveLayer.image),
                    onMove: onMoveImage ?? (_, _) {},
                    child: OverlayImageView(
                      path: overlayImagePath!,
                      canvasWidth: canvas.width,
                      scale: imageScale,
                    ),
                  ),

                if (overlayText != null && overlayText!.trim().isNotEmpty)
                  OverlayLayer(
                    x: textX,
                    y: textY,
                    canvasSize: canvas,
                    selected: activeLayer == ActiveLayer.text,
                    onTap: () => onSelectLayer(ActiveLayer.text),
                    onMove: onMoveText ?? (_, _) {},
                    child: OverlayTextView(
                      text: overlayText!,
                      canvasWidth: canvas.width,
                      scale: textScale,
                    ),
                  ),

                if (showTimecode)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: IgnorePointer(
                      child: MediaChip(
                        label: timecode,
                        radius: 5,
                        background: const Color(0xA608080A),
                        style: AppTextStyles.timecode,
                      ),
                    ),
                  ),

                if (showWatermark)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: IgnorePointer(
                      child: MediaChip(
                        label: 'SIPHON FREE',
                        radius: 5,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        background: const Color(0x8C08080A),
                        style: AppTextStyles.mono(
                          size: 9,
                          weight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
