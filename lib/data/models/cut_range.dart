/// A stretch of the source that the export leaves out.
///
/// Cuts are interior removals, distinct from the outer trim: trimming decides
/// where the piece begins and ends, cutting takes bites out of the middle. A
/// clip can carry any number of them.
class CutRange {
  const CutRange({required this.start, required this.end});

  final Duration start;
  final Duration end;

  Duration get length {
    final span = end - start;
    return span.isNegative ? Duration.zero : span;
  }

  bool get isEmpty => length == Duration.zero;

  bool overlaps(CutRange other) => start < other.end && other.start < end;

  CutRange merge(CutRange other) => CutRange(
    start: start < other.start ? start : other.start,
    end: end > other.end ? end : other.end,
  );

  CutRange clampTo(Duration lower, Duration upper) => CutRange(
    start: start < lower ? lower : (start > upper ? upper : start),
    end: end > upper ? upper : (end < lower ? lower : end),
  );
}

/// A stretch that survives — what actually gets rendered.
typedef Segment = ({Duration start, Duration end});

/// Reduce [cuts] to a tidy, non-overlapping, ordered list inside the bounds.
///
/// Cuts arrive in whatever order they were made and may well overlap each
/// other; the encoder needs them disjoint and sorted before it can work out
/// what is left.
List<CutRange> normaliseCuts(
  List<CutRange> cuts,
  Duration lower,
  Duration upper,
) {
  final bounded =
      cuts.map((c) => c.clampTo(lower, upper)).where((c) => !c.isEmpty).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  final merged = <CutRange>[];
  for (final cut in bounded) {
    if (merged.isNotEmpty &&
        (merged.last.overlaps(cut) || merged.last.end == cut.start)) {
      merged[merged.length - 1] = merged.last.merge(cut);
    } else {
      merged.add(cut);
    }
  }
  return merged;
}

/// What is left of [lower]–[upper] once [cuts] are taken out.
List<Segment> segmentsFor(List<CutRange> cuts, Duration lower, Duration upper) {
  if (upper <= lower) return const [];

  final segments = <Segment>[];
  var cursor = lower;

  for (final cut in normaliseCuts(cuts, lower, upper)) {
    if (cut.start > cursor) {
      segments.add((start: cursor, end: cut.start));
    }
    if (cut.end > cursor) cursor = cut.end;
  }
  if (cursor < upper) segments.add((start: cursor, end: upper));

  return segments;
}
