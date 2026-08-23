import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/utils/formatters.dart';

/// One block on the clip track, reduced to what the widget has to draw.
class ClipView {
  const ClipView({
    required this.start,
    required this.end,
    required this.length,
    this.label,
    this.frames = const [],
    this.isBase = true,
    this.isPhoto = false,
    this.marked = false,
  });

  /// Where this block sits in the finished piece, 0–1 of the whole running
  /// time. The track is the *output*, not the source file, which is the only
  /// way a repeated moment or a second video can be shown at all.
  final double start;
  final double end;

  /// How long the block runs, for its caption.
  final Duration length;

  /// Which file it came from, when that is not the clip the editor was opened
  /// on. Only the icon uses it now — the badge reads its length instead, which
  /// is the one thing you need off a timeline at a glance, and the one thing
  /// that always fits.
  final String? label;

  /// Frames from this stretch of the source, drawn behind the block.
  final List<String> frames;

  final bool isBase;
  final bool isPhoto;

  /// One of several in hand, rather than the single selection.
  final bool marked;
}

/// What a drag on the track is doing. Decided once, when the finger lands.
enum _Drag { scrub, cutStart, cutEnd, moveClip, trimStart, trimEnd }

/// The running order as a row of clips — the editor's main surface.
///
/// The old track drew the *source*: one strip with trim guides at its ends
/// and holes where the cuts were. That made the whole video permanently
/// selected and nothing else selectable at all. This draws the *pieces*: a
/// cut splits a block in two, each one is its own object, and selecting one
/// is what every other gesture is about.
///
/// One gesture owner for the whole row, mode fixed at touch-down. The `+`
/// buttons on a selected clip are the only children that take input, and they
/// are taps, so a drag that starts on one still reaches the track.
///
/// The three gestures do not overlap, which is the point: **hold** picks a
/// clip up, **tap** moves the playhead and puts whatever was held down, and
/// **drag** carries whatever is in hand. Tapping used to do both jobs, and a
/// finger cannot say which one it meant.
class ClipTrack extends StatefulWidget {
  const ClipTrack({
    super.key,
    required this.clips,
    required this.playhead,
    required this.selectedIndex,
    required this.onSelect,
    required this.onScrub,
    required this.onReorder,
    required this.onLift,
    required this.onTrimStart,
    required this.onTrimEnd,
    required this.onDragCutStart,
    required this.onDragCutEnd,
    this.isCutting = false,
    this.isMoving = false,
    this.cutStart = 0,
    this.cutEnd = 0,
    this.pieceDuration = Duration.zero,
  });

  final List<ClipView> clips;

  /// 0–1 across the whole piece.
  final double playhead;

  final int? selectedIndex;

  /// Null puts the held clip down.
  final ValueChanged<int?> onSelect;

  final ValueChanged<double> onScrub;

  /// Drop the clip at [from] into position [to] in the running order.
  final void Function(int from, int to) onReorder;

  /// Send a clip to a layer of its own — up for in front, down for behind.
  final void Function(int index, bool above) onLift;

  /// Drag the ends of the clip in hand. The delta is a fraction of the piece,
  /// so a drag moves the edge the distance it looks like it should.
  final void Function(int index, double deltaFraction) onTrimStart;
  final void Function(int index, double deltaFraction) onTrimEnd;

  /// Both are 0–1 across the whole piece.
  final ValueChanged<double> onDragCutStart;
  final ValueChanged<double> onDragCutEnd;

  /// True while a cut is being placed inside the selected clip.
  final bool isCutting;

  /// True while a move is being marked out over the selected layer. Marked
  /// out with the same two handles and drawn unlike a cut on purpose: one
  /// takes material away and the other only says when something happens.
  final bool isMoving;
  final double cutStart;
  final double cutEnd;

  /// Runtime of the whole piece, for the handle timecodes.
  final Duration pieceDuration;

  /// How close a finger must land to claim a cut handle.
  static const double _grabRadius = 26;

  static const double _rowTop = 14;
  static const double _rowHeight = 54;
  static const double _height = 92;

  /// How far a clip has to travel upward or downward before the drag stops
  /// being a reorder and becomes a lift onto its own layer.
  static const double _liftThreshold = 26;

  /// The grab zone at each end of the clip in hand.
  static const double _grip = 16;

  @override
  State<ClipTrack> createState() => _ClipTrackState();
}

class _ClipTrackState extends State<ClipTrack> {
  _Drag _mode = _Drag.scrub;

  double _width = 1;

  /// The finger's x in track coordinates, accumulated from deltas — a handle
  /// moves as it is dragged, so an absolute local position would chase itself.
  double _x = 0;

  /// Travel since the drag began, for the clip being carried.
  double _dx = 0;
  double _dy = 0;

  /// Which clip is under the finger, while one is being carried.
  int? _carried;

  double get _fraction => (_x / _width).clamp(0.0, 1.0);

  /// A range is being marked out — a cut, or a move.
  bool get _marking => widget.isCutting || widget.isMoving;

  /// True once a carried clip has been lifted clear of the row.
  bool get _isLifting => _dy.abs() > ClipTrack._liftThreshold;

  int? _clipAt(double fraction) {
    for (var i = 0; i < widget.clips.length; i++) {
      final clip = widget.clips[i];
      if (fraction >= clip.start && fraction <= clip.end) return i;
    }
    return null;
  }

  /// Where a carried clip would be dropped: the slot whose midpoint the
  /// clip's own midpoint has passed.
  int get _dropIndex {
    final from = _carried;
    if (from == null) return 0;
    final clip = widget.clips[from];
    final centre = ((clip.start + clip.end) / 2) + (_dx / _width);

    var to = 0;
    for (var i = 0; i < widget.clips.length; i++) {
      if (i == from) continue;
      final other = widget.clips[i];
      if (centre > (other.start + other.end) / 2) {
        to = i > from ? i : i + 1;
      }
    }
    return to.clamp(0, widget.clips.length - 1);
  }

  /// A horizontal drag has been claimed. [local] is where the finger went
  /// down, not where it is now — the slop it travelled getting here is
  /// delivered as the first update.
  void _onDown(Offset local) {
    _x = local.dx;
    _dx = 0;
    _dy = 0;
    _carried = null;

    if (_marking) {
      // Placing a mark: its two ends are the only things to aim at.
      final toLeft = (local.dx - widget.cutStart * _width).abs();
      final toRight = (local.dx - widget.cutEnd * _width).abs();
      if (toLeft > ClipTrack._grabRadius && toRight > ClipTrack._grabRadius) {
        _mode = _Drag.scrub;
        widget.onScrub(_fraction);
        return;
      }
      _mode = toLeft <= toRight ? _Drag.cutStart : _Drag.cutEnd;
      _dispatch();
      return;
    }

    // Selecting is the default and moving is what selecting unlocks: a drag
    // only touches a clip that is already in hand, so scrubbing past the rest
    // of the row never disturbs the order.
    final held = widget.selectedIndex;
    if (held != null && held < widget.clips.length) {
      final clip = widget.clips[held];
      final left = clip.start * _width;
      final right = clip.end * _width;

      // The ends trim, the middle carries. Ends first: they are the smaller
      // target and the one you have to aim at.
      if ((local.dx - left).abs() <= ClipTrack._grip) {
        _mode = _Drag.trimStart;
        return;
      }
      if ((local.dx - right).abs() <= ClipTrack._grip) {
        _mode = _Drag.trimEnd;
        return;
      }
      if (local.dx > left && local.dx < right) {
        _mode = _Drag.moveClip;
        _carried = held;
        return;
      }
    }

    _mode = _Drag.scrub;
    widget.onScrub(_fraction);
  }

  /// Holding is how a clip is picked up. It lands on the clip under the
  /// finger and carries straight on into a drag, so pick-up and move are one
  /// gesture rather than two.
  void _onLongPress(Offset local) {
    if (_marking) return;

    final hit = _clipAt((local.dx / _width).clamp(0.0, 1.0));
    if (hit == null) return;

    HapticFeedback.selectionClick();
    widget.onSelect(hit);
    setState(() {
      _mode = _Drag.moveClip;
      _carried = hit;
      _dx = 0;
      _dy = 0;
    });
  }

  /// A long press reports where it has travelled since it started, not how
  /// far it moved this frame.
  void _onLongPressMove(Offset fromOrigin) {
    if (_mode != _Drag.moveClip) return;
    setState(() {
      _dx = fromOrigin.dx;
      _dy = fromOrigin.dy;
    });
  }

  void _onUpdate(Offset delta) {
    if (_mode == _Drag.moveClip) {
      setState(() {
        _dx += delta.dx;
        _dy += delta.dy;
      });
      return;
    }

    final held = widget.selectedIndex;
    if (_mode == _Drag.trimStart && held != null) {
      widget.onTrimStart(held, _width == 0 ? 0 : delta.dx / _width);
      return;
    }
    if (_mode == _Drag.trimEnd && held != null) {
      widget.onTrimEnd(held, _width == 0 ? 0 : delta.dx / _width);
      return;
    }

    _x = (_x + delta.dx).clamp(0.0, _width);
    _dispatch();
  }

  void _onEnd() {
    final from = _carried;
    if (_mode == _Drag.moveClip && from != null) {
      if (_isLifting) {
        widget.onLift(from, _dy < 0);
      } else {
        final to = _dropIndex;
        if (to != from) widget.onReorder(from, to);
      }
    }
    setState(() {
      _mode = _Drag.scrub;
      _carried = null;
      _dx = 0;
      _dy = 0;
    });
  }

  void _dispatch() => switch (_mode) {
    _Drag.scrub => widget.onScrub(_fraction),
    _Drag.cutStart => widget.onDragCutStart(_fraction),
    _Drag.cutEnd => widget.onDragCutEnd(_fraction),
    // All carried in deltas by [_onUpdate], not in positions.
    _Drag.moveClip || _Drag.trimStart || _Drag.trimEnd => null,
  };

  /// A tap means "go here", and puts down whatever was in hand.
  ///
  /// It never picks anything up. That is what makes it safe to aim the
  /// playhead into the middle of a clip — which is exactly where a cut has to
  /// be placed — without the clip jumping into your hand as you do it.
  void _onTapUp(Offset local) {
    if (_marking) return;
    widget.onScrub((local.dx / _width).clamp(0.0, 1.0));
    widget.onSelect(null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      final selected = widget.selectedIndex;

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        // A clip has to sit under the finger exactly. The default swallows
        // the slop travelled before the drag was recognised, which on a track
        // this size is the difference between one slot and the next.
        dragStartBehavior: DragStartBehavior.down,
        onTapUp: (d) => _onTapUp(d.localPosition),
        onLongPressStart: (d) => _onLongPress(d.localPosition),
        onLongPressMoveUpdate: (d) => _onLongPressMove(d.localOffsetFromOrigin),
        onLongPressEnd: (_) => _onEnd(),
        // Deliberately no onLongPressCancel: it fires on every quick tap and
        // every drag that beat the timer, and tearing the carry down there
        // would cancel the drag of an already-held clip before it started.
        //
        // Horizontal only, not a pan: the page under this scrolls, and a pan
        // recognizer would swallow every upward flick that happened to start
        // on the strip. Carrying a clip vertically is reached through the
        // hold above, which wins the arena outright and can then go anywhere.
        onHorizontalDragStart: (d) => _onDown(d.localPosition),
        onHorizontalDragUpdate: (d) => _onUpdate(d.delta),
        onHorizontalDragEnd: (_) => _onEnd(),
        onHorizontalDragCancel: _onEnd,
        child: SizedBox(
          height: ClipTrack._height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < widget.clips.length; i++)
                _positioned(i, isCarried: i == _carried),

              // Where a carried clip will land, drawn in the row it left.
              if (_carried != null && !_isLifting) _dropMarker(),

              if (_carried != null && _isLifting) _liftHint(),

              Positioned(
                top: ClipTrack._rowTop - 4,
                height: ClipTrack._rowHeight + 8,
                left: (_width - 2) * widget.playhead.clamp(0.0, 1.0),
                child: IgnorePointer(
                  child: Container(
                    width: 2,
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.textPrimary.withValues(alpha: 0.45),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (_marking) ...[
                _cutBand(),
                _Handle(
                  x: widget.cutStart * _width,
                  isStart: true,
                  label: Formatters.timecode(
                    widget.pieceDuration * widget.cutStart,
                  ),
                ),
                _Handle(
                  x: widget.cutEnd * _width,
                  isStart: false,
                  label: Formatters.timecode(
                    widget.pieceDuration * widget.cutEnd,
                  ),
                ),
              ] else if (selected != null &&
                  selected < widget.clips.length &&
                  _carried == null)
                ..._grips(selected),
            ],
          ),
        ),
      );
    },
  );

  Widget _positioned(int i, {required bool isCarried}) {
    final clip = widget.clips[i];
    final left = clip.start * _width;
    final width = ((clip.end - clip.start) * _width).clamp(2.0, _width);

    return Positioned(
      left: left + (isCarried ? _dx : 0),
      width: width,
      top: ClipTrack._rowTop + (isCarried ? _dy.clamp(-14.0, 14.0) : 0),
      height: ClipTrack._rowHeight,
      child: IgnorePointer(
        child: Opacity(
          opacity: isCarried ? 0.92 : 1,
          child: _Clip(
            clip: clip,
            selected: i == widget.selectedIndex || clip.marked,
            dimmed: widget.isCutting && i != widget.selectedIndex,
            carried: isCarried,
          ),
        ),
      ),
    );
  }

  /// The slot a carried clip would drop into.
  Widget _dropMarker() {
    final to = _dropIndex;
    final clips = widget.clips;
    final at = to <= 0
        ? 0.0
        : to >= clips.length
        ? 1.0
        : clips[to].start;

    return Positioned(
      left: (at * _width - 1.5).clamp(0.0, _width - 3),
      top: ClipTrack._rowTop - 3,
      width: 3,
      height: ClipTrack._rowHeight + 6,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.selection,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  /// Says what letting go now would do, while a clip is held clear of the row.
  Widget _liftHint() => Positioned(
    left: 0,
    right: 0,
    top: _dy < 0 ? 0.0 : ClipTrack._height - 16,
    height: 16,
    child: IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.selection,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            _dy < 0 ? 'NEW LAYER · IN FRONT' : 'NEW LAYER · BEHIND',
            style: AppTextStyles.mono(
              size: 8,
              weight: FontWeight.w700,
              color: AppColors.onSelection,
            ),
          ),
        ),
      ),
    ),
  );

  /// The stretch being marked out — taken away by a cut, or spent travelling
  /// by a move. A move is hollow and labelled, because nothing is being
  /// removed and a solid band would say otherwise.
  Widget _cutBand() => Positioned(
    left: (widget.cutStart * _width).clamp(0.0, _width),
    width: ((widget.cutEnd - widget.cutStart) * _width).clamp(0.0, _width),
    top: ClipTrack._rowTop,
    height: ClipTrack._rowHeight,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.isMoving ? Colors.transparent : AppColors.selectionTint,
          border: Border.all(
            color: AppColors.selection,
            width: 2,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
          borderRadius: BorderRadius.circular(7),
        ),
        child: widget.isMoving
            ? const Center(
                child: Icon(
                  Icons.open_with,
                  size: 13,
                  color: AppColors.selection,
                ),
              )
            : null,
      ),
    ),
  );

  /// The two ends of the clip in hand, which is where it is trimmed.
  List<Widget> _grips(int index) {
    final clip = widget.clips[index];
    return [
      _GripView(x: clip.start * _width, isStart: true),
      _GripView(x: clip.end * _width, isStart: false),
    ];
  }
}

/// One block: its frames, its length, and whether it is in hand.
class _Clip extends StatelessWidget {
  const _Clip({
    required this.clip,
    required this.selected,
    required this.dimmed,
    required this.carried,
  });

  final ClipView clip;
  final bool selected;
  final bool dimmed;
  final bool carried;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 1),
    clipBehavior: Clip.hardEdge,
    decoration: BoxDecoration(
      color: clip.isBase ? AppColors.trackDim : AppColors.track,
      borderRadius: BorderRadius.circular(7),
      border: Border.all(
        color: selected ? AppColors.selection : AppColors.line,
        width: selected ? 2 : 1,
      ),
      boxShadow: carried
          ? [
              BoxShadow(
                color: AppColors.selection.withValues(alpha: 0.4),
                blurRadius: 14,
              ),
            ]
          : null,
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (clip.frames.isNotEmpty)
          Row(
            children: [
              for (final frame in clip.frames)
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
        if (dimmed)
          ColoredBox(color: AppColors.editorBackground.withValues(alpha: 0.62)),
        // A tick, so a set in hand is countable at a glance rather than
        // inferred from which borders happen to be lit.
        if (clip.marked)
          Align(
            alignment: Alignment.topRight,
            child: Container(
              margin: const EdgeInsets.all(3),
              width: 13,
              height: 13,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.selection,
              ),
              child: const Icon(
                Icons.check,
                size: 9,
                color: AppColors.onSelection,
              ),
            ),
          ),
        Align(
          alignment: Alignment.bottomLeft,
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.editorBackground.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!clip.isBase) ...[
                  Icon(
                    clip.isPhoto ? Icons.image_outlined : Icons.movie_outlined,
                    size: 8,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 3),
                ],
                // Flexible, not bare: a Row that sizes to its children hands
                // a Text its natural width, and a long label then overflows
                // the badge by a fraction of a pixel.
                Flexible(
                  child: Text(
                    Formatters.duration(clip.length),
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
          ),
        ),
      ],
    ),
  );
}

/// The handle on one end of the clip in hand. Drawn inside the clip so it
/// never overlaps its neighbour's, and so it reads as belonging to this one.
class _GripView extends StatelessWidget {
  const _GripView({required this.x, required this.isStart});

  final double x;
  final bool isStart;

  static const double _width = 9;

  @override
  Widget build(BuildContext context) => Positioned(
    left: isStart ? x + 1 : x - _width - 1,
    top: ClipTrack._rowTop + 4,
    width: _width,
    height: ClipTrack._rowHeight - 8,
    child: IgnorePointer(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.selection,
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(isStart ? 4 : 1),
            right: Radius.circular(isStart ? 1 : 4),
          ),
        ),
        child: Center(
          child: Container(
            width: 1.5,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.onSelection.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A cut handle: a tall grip with its exact timecode under it.
///
/// The positioned box is as wide as the label, not as wide as the grip, and
/// the grip is centred inside it — an OverflowBox inside a Column would size
/// itself to infinity and take the layout down with it.
class _Handle extends StatelessWidget {
  const _Handle({required this.x, required this.isStart, required this.label});

  final double x;
  final bool isStart;
  final String label;

  static const double _grip = 12;
  static const double _labelWidth = 70;

  @override
  Widget build(BuildContext context) => Positioned(
    left: x - _labelWidth / 2,
    top: 6,
    width: _labelWidth,
    height: ClipTrack._height - 6,
    child: IgnorePointer(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: _grip,
            height: ClipTrack._rowHeight + 12,
            decoration: BoxDecoration(
              color: AppColors.selection,
              borderRadius: BorderRadius.horizontal(
                left: Radius.circular(isStart ? 5 : 2),
                right: Radius.circular(isStart ? 2 : 5),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.selection.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: 2,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.onSelection.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: AppTextStyles.mono(
              size: 9,
              weight: FontWeight.w700,
              color: AppColors.selection,
            ),
          ),
        ],
      ),
    ),
  );
}
