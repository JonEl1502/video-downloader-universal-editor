import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../app/theme/app_colors.dart';
import '../look_filters.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../data/models/edit_layer.dart';

/// One source drawn on the canvas — a grid panel or a floating overlay.
class StagePiece {
  const StagePiece({
    required this.id,
    this.player,
    this.imagePath,
    this.label,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 0.34,
    this.selected = false,
    this.fill = false,
    this.live = true,
    this.look,
  });

  /// Null for the base clip, which cannot be removed or re-placed.
  final String? id;

  final VideoPlayerController? player;
  final String? imagePath;

  /// Shown in the corner of a panel so it is obvious which clip is which.
  final String? label;

  /// Overlay placement, as a fraction of the canvas.
  final double x;
  final double y;
  final double scale;

  final bool selected;

  /// This piece's own grade, when it grades itself. The stage-wide filter
  /// handles the base track; a layer that was graded separately cannot use it.
  final String? look;

  /// Fill the cell and crop the overflow. Off by default: a split screen is
  /// usually holding clips shot at different ratios, and cropping them to a
  /// shared cell shape throws away the sides of every one that does not match.
  final bool fill;

  /// False when the playhead is outside this layer's window. It still draws,
  /// dimmed — a layer you cannot see is a layer you cannot place, and blank
  /// black is indistinguishable from broken.
  final bool live;
}

/// The composited picture: the grid, then anything floating over it.
///
/// This lays panels out with the same normalised cell rectangles the encoder
/// uses, so what you arrange here is what renders. Each cell fills and crops
/// exactly as `scale`+`crop` will.
class CanvasStage extends StatelessWidget {
  const CanvasStage({
    super.key,
    required this.layout,
    required this.panels,
    required this.overlays,
    required this.onSelect,
    required this.onMoveOverlay,
  });

  final CanvasLayout layout;

  /// Panel zero is the base clip.
  final List<StagePiece> panels;

  final List<StagePiece> overlays;

  final ValueChanged<String?> onSelect;
  final void Function(String id, double x, double y) onMoveOverlay;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final cells = layout.cells;

      return Stack(
        fit: StackFit.expand,
        children: [
          Container(color: Colors.black),

          for (var i = 0; i < panels.length && i < cells.length; i++)
            Positioned(
              left: cells[i].$1 * size.width,
              top: cells[i].$2 * size.height,
              width: cells[i].$3 * size.width,
              height: cells[i].$4 * size.height,
              child: _Panel(
                piece: panels[i],
                // A single full-frame panel needs no chrome; a grid does.
                showChrome: cells.length > 1,
                onTap: () => onSelect(panels[i].id),
              ),
            ),

          for (final piece in overlays)
            _Overlay(
              piece: piece,
              canvas: size,
              onTap: () => onSelect(piece.id),
              onMove: (x, y) => onMoveOverlay(piece.id!, x, y),
            ),
        ],
      );
    },
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.piece,
    required this.showChrome,
    required this.onTap,
  });

  final StagePiece piece;
  final bool showChrome;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: Opacity(
            opacity: piece.live ? 1 : 0.35,
            child: MediaSurface(piece: piece),
          ),
        ),
        if (showChrome && piece.selected)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.selection, width: 2),
                ),
              ),
            ),
          ),
        if (showChrome && piece.label != null)
          Positioned(
            left: 6,
            top: 6,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.mediaScrim,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  piece.label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: AppColors.mediaChipText,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A piece under its own grade, when it has one.
class _Graded extends StatelessWidget {
  const _Graded({required this.piece});

  final StagePiece piece;

  @override
  Widget build(BuildContext context) {
    final surface = MediaSurface(piece: piece);
    final filter = piece.look == null ? null : lookFilter(piece.look!);
    if (filter == null) return surface;
    return ColorFiltered(colorFilter: filter, child: surface);
  }
}

class _Overlay extends StatelessWidget {
  const _Overlay({
    required this.piece,
    required this.canvas,
    required this.onTap,
    required this.onMove,
  });

  final StagePiece piece;
  final Size canvas;
  final VoidCallback onTap;
  final void Function(double x, double y) onMove;

  @override
  Widget build(BuildContext context) {
    final width = canvas.width * piece.scale;

    return Positioned(
      left: piece.x * canvas.width - width / 2,
      top: piece.y * canvas.height - width * 9 / 16 / 2,
      width: width,
      child: GestureDetector(
        onTap: onTap,
        onPanStart: (_) => onTap(),
        onPanUpdate: (details) {
          if (canvas.width == 0 || canvas.height == 0) return;
          onMove(
            (piece.x + details.delta.dx / canvas.width).clamp(0.06, 0.94),
            (piece.y + details.delta.dy / canvas.height).clamp(0.06, 0.94),
          );
        },
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: piece.live ? 1 : 0.35,
                  child: _Graded(piece: piece),
                ),
                if (piece.selected)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.selection,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(8),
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

/// The raw frame inside its box.
///
/// By default the whole frame is shown at its own aspect ratio, letterboxed
/// into the cell — so a portrait clip and a landscape one can sit side by side
/// and both stay intact. [StagePiece.fill] switches to filling and cropping.
///
/// Guards the zero-size case deliberately: a `BoxFit.cover` around a widget
/// with no intrinsic size scales by infinity, which shows up as an overflow of
/// "Infinity pixels" and takes the layout with it.
class MediaSurface extends StatelessWidget {
  const MediaSurface({super.key, required this.piece});

  final StagePiece piece;

  @override
  Widget build(BuildContext context) {
    final fit = piece.fill ? BoxFit.cover : BoxFit.contain;
    final player = piece.player;

    if (player != null && player.value.isInitialized) {
      final size = player.value.size;
      if (size.width > 0 && size.height > 0) {
        return FittedBox(
          fit: fit,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: VideoPlayer(player),
          ),
        );
      }
    }

    final path = piece.imagePath;
    if (path != null && File(path).existsSync()) {
      return Image.file(File(path), fit: fit);
    }

    return Container(color: AppColors.surfaceAlt);
  }
}
