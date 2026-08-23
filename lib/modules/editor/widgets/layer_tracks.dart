import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/url_utils.dart';
import '../../../data/models/edit_layer.dart';

/// Everything in the piece that is not the running order, laid out under it.
///
/// One bar per added source, plus a bar each for the things the tool panels
/// burn in — the base audio, the text, a placed image. Each bar sits where its
/// material starts and is as wide as it runs, measured against the whole
/// piece, so the stack reads as a score. Dragging one sideways slides that
/// source in time, which is how a reaction lands on the right beat or a music
/// bed comes in late.
///
/// The bars carry their own frames. A layer you added is a real piece of film
/// and looking like one is how you find it again among four others.
class LayerTracks extends StatelessWidget {
  const LayerTracks({
    super.key,
    required this.layers,
    required this.timelineDuration,
    required this.playhead,
    required this.selectedId,
    required this.onNudge,
    required this.onSelect,
    required this.onTrimStart,
    required this.onTrimEnd,
    required this.audioLabel,
    required this.framesFor,
    required this.onScrub,
    this.hasText = false,
    this.overlayImagePath,
  });

  final List<EditLayer> layers;
  final Duration timelineDuration;

  /// 0–1 across the whole piece.
  final double playhead;

  final String? selectedId;

  /// [deltaFraction] is of the whole piece.
  final void Function(String id, double deltaFraction) onNudge;

  final ValueChanged<String?> onSelect;

  /// A tap anywhere on a bar moves the playhead, exactly as it does on the
  /// clip track. [fraction] is 0–1 across the piece.
  final ValueChanged<double> onScrub;

  /// Trim an added clip. The fraction is across that clip's *own* source, not
  /// the master timeline.
  final void Function(String id, double fraction) onTrimStart;
  final void Function(String id, double fraction) onTrimEnd;

  /// Frames for a layer's source — a photo answers with itself.
  final List<String> Function(EditLayer layer) framesFor;

  /// The base clip's level, which runs the length of the piece.
  final String audioLabel;

  /// Whether the Text panel has anything in it.
  final bool hasText;

  /// A picture placed by the Image panel, burned in over the whole piece.
  final String? overlayImagePath;

  static const double _rowHeight = 26;

  @override
  Widget build(BuildContext context) {
    final total = timelineDuration.inMilliseconds;

    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Column(
              children: [
                // Layers come first, hard up against the track they sit over.
                // A gap between a clip and the layer covering it is a lie
                // about how far apart they are in the piece.
                for (final layer in layers)
                  _Row(
                    layer: layer,
                    frames: framesFor(layer),
                    total: total,
                    width: constraints.maxWidth,
                    selected: selectedId == layer.id,
                    onSelect: onSelect,
                    onScrub: onScrub,
                    onNudge: (dx) => onNudge(
                      layer.id,
                      constraints.maxWidth == 0 ? 0 : dx / constraints.maxWidth,
                    ),
                    onTrimStart: (fraction) => onTrimStart(layer.id, fraction),
                    onTrimEnd: (fraction) => onTrimEnd(layer.id, fraction),
                  ),

                // Burned-in material runs the whole piece and cannot be
                // placed, so it goes last as a full-width bar — present, but
                // not competing with the things that do have a position.
                if (layers.isNotEmpty) const SizedBox(height: 3),
                _FullRow(icon: Icons.graphic_eq, label: audioLabel),
                if (hasText) const _FullRow(icon: Icons.title, label: 'TEXT'),
                if (overlayImagePath != null)
                  _FullRow(
                    icon: Icons.image_outlined,
                    label: 'IMAGE',
                    thumb: overlayImagePath,
                  ),
              ],
            ),
            // The same playhead, carried down the stack so the bars can be
            // lined up against it.
            Positioned(
              top: 0,
              bottom: 0,
              left: (constraints.maxWidth - 1) * playhead.clamp(0.0, 1.0),
              child: IgnorePointer(
                child: Container(
                  width: 1,
                  color: AppColors.textPrimary.withValues(alpha: 0.45),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Something that runs the whole piece and is not placed in time.
class _FullRow extends StatelessWidget {
  const _FullRow({required this.icon, required this.label, this.thumb});

  final IconData icon;
  final String label;
  final String? thumb;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: SizedBox(
      height: 16,
      child: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: AppColors.textPrimary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Row(
          children: [
            if (thumb != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.file(
                  File(thumb!),
                  width: 12,
                  height: 12,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      Icon(icon, size: 10, color: AppColors.textGhost),
                ),
              ),
              const SizedBox(width: 5),
            ] else ...[
              Icon(icon, size: 10, color: AppColors.textGhost),
              const SizedBox(width: 5),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: AppTextStyles.trackLabel.copyWith(
                  color: AppColors.textGhost,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.layer,
    required this.frames,
    required this.total,
    required this.width,
    required this.selected,
    required this.onSelect,
    required this.onScrub,
    required this.onNudge,
    required this.onTrimStart,
    required this.onTrimEnd,
  });

  final EditLayer layer;
  final List<String> frames;
  final int total;
  final double width;
  final bool selected;
  final ValueChanged<String?> onSelect;
  final ValueChanged<double> onScrub;
  final ValueChanged<double> onNudge;
  final ValueChanged<double> onTrimStart;
  final ValueChanged<double> onTrimEnd;

  /// Grab zone at each end of a selected bar.
  static const double _grip = 18;

  @override
  Widget build(BuildContext context) {
    final safeTotal = total <= 0 ? 1 : total;
    final left = (layer.offset.inMilliseconds / safeTotal) * width;
    final barWidth = (layer.trimmedDuration.inMilliseconds / safeTotal) * width;

    /// A pixel drag is a duration at master scale; applied to this clip's own
    /// trim it becomes a fraction of its source.
    double trimFractionFrom(Duration current, double dx) {
      if (layer.sourceDuration == Duration.zero) return 0;
      final deltaMs = dx / width * safeTotal;
      final target = current.inMilliseconds + deltaMs;
      return (target / layer.sourceDuration.inMilliseconds).clamp(0.0, 1.0);
    }

    return SizedBox(
      height: LayerTracks._rowHeight,
      child: Stack(
        children: [
          Positioned(
            left: left.clamp(0.0, width),
            width: barWidth.clamp(28.0, width),
            top: 2,
            bottom: 2,
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // The same three gestures as the clip track, because a
                  // layer is the same kind of thing: hold picks it up, a tap
                  // moves the playhead and puts it down, and a drag carries
                  // whatever is already in hand.
                  onTap: () {
                    onScrub(((left + barWidth / 2) / width).clamp(0.0, 1.0));
                    onSelect(null);
                  },
                  onLongPress: () {
                    HapticFeedback.selectionClick();
                    onSelect(layer.id);
                  },
                  // Horizontal only: the page scrolls, and a pan here would
                  // eat every flick that started on a bar.
                  onHorizontalDragUpdate: (d) {
                    if (!selected) return;
                    onNudge(d.delta.dx);
                  },
                  child: _Body(
                    layer: layer,
                    frames: frames,
                    selected: selected,
                  ),
                ),

                // Trim ends appear once the clip is selected, so an unselected
                // bar can be slid without accidentally shortening it.
                if (selected) ...[
                  _Grip(
                    alignment: Alignment.centerLeft,
                    onDrag: (dx) =>
                        onTrimStart(trimFractionFrom(layer.trimStart, dx)),
                  ),
                  _Grip(
                    alignment: Alignment.centerRight,
                    onDrag: (dx) =>
                        onTrimEnd(trimFractionFrom(layer.trimEnd, dx)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.layer,
    required this.frames,
    required this.selected,
  });

  final EditLayer layer;
  final List<String> frames;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.hardEdge,
    decoration: BoxDecoration(
      color: selected ? AppColors.track : AppColors.trackDim,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(
        color: selected ? AppColors.selection : AppColors.line,
        width: selected ? 1.5 : 1,
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (frames.isNotEmpty)
          Row(
            children: [
              for (final frame in frames)
                Expanded(
                  child: Image.file(
                    File(frame),
                    fit: BoxFit.cover,
                    height: double.infinity,
                    // The track redraws with the playhead; holding the last
                    // frame keeps it from flickering, and a thumbnail never
                    // needs more than a thumbnail's worth of pixels.
                    gaplessPlayback: true,
                    cacheWidth: 96,
                    // A frame that vanished mid-session should leave a gap,
                    // not an exception.
                    errorBuilder: (_, _, _) =>
                        ColoredBox(color: AppColors.trackDim),
                  ),
                ),
            ],
          ),
        // A scrim so the label stays readable over whatever the frames are.
        ColoredBox(
          color: AppColors.editorBackground.withValues(
            alpha: frames.isEmpty ? 0 : 0.45,
          ),
        ),
        // How much of the bar's caption fits depends on how wide the bar
        // is, and a short layer late in a long piece is only a few pixels of
        // it. Asking for the icon, the name and the timing regardless is what
        // made a thirteen-pixel bar overflow by sixty-eight.
        LayoutBuilder(
          builder: (context, box) {
            final room = box.maxWidth;
            final ink = selected ? AppColors.textPrimary : AppColors.textDim3;
            if (room < 22) return const SizedBox.shrink();

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Row(
                children: [
                  Icon(
                    switch (layer.role) {
                      LayerRole.panel => Icons.dashboard_outlined,
                      LayerRole.overlay =>
                        layer.isCamera
                            ? Icons.videocam_outlined
                            : layer.kind == MediaKind.photo
                            ? Icons.image_outlined
                            : Icons.picture_in_picture_alt_outlined,
                      LayerRole.audio => Icons.graphic_eq,
                    },
                    size: 11,
                    color: ink,
                  ),
                  if (room >= 120) ...[
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        layer.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.mono(
                          size: 8.5,
                          weight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  // Where this clip starts, and how long it runs — the last
                  // thing to be dropped, because placing it is a reading
                  // rather than a guess.
                  if (room >= 74)
                    Flexible(
                      child: Text(
                        '${Formatters.timecode(layer.offset)}'
                        ' · ${Formatters.duration(layer.trimmedDuration)}',
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: AppTextStyles.mono(
                          size: 8,
                          weight: FontWeight.w700,
                          color: selected
                              ? AppColors.selection
                              : AppColors.textDim2,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );
}

class _Grip extends StatelessWidget {
  const _Grip({required this.alignment, required this.onDrag});

  final Alignment alignment;
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
      child: Container(
        width: _Row._grip,
        alignment: Alignment.center,
        color: Colors.transparent,
        child: Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: AppColors.selection,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );
}
