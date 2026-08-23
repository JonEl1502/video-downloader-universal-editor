/// A block on the editor's video track, derived from the real trim points.
class TimelineClip {
  const TimelineClip({
    required this.label,
    required this.start,
    required this.end,
    required this.isSelected,
  });

  final String label;
  final Duration start;
  final Duration end;

  /// The kept region between the trim handles.
  final bool isSelected;

  Duration get length => end - start;
}
