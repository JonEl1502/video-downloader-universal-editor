/// One stretch of one file, in the order it plays.
///
/// The editor's default model is subtractive — an outer trim with bites taken
/// out of the middle — and that is enough right up until material has to
/// appear twice, out of order, or from a second file. None of those can be
/// expressed as "what is left". A sequence can: it is the output, stated as
/// the ranges that make it, so repeating a moment is just listing it twice.
class SourceSegment {
  const SourceSegment({
    required this.start,
    required this.end,
    this.sourcePath,
    this.isPhoto = false,
    this.label,
    this.volume = 1.0,
    this.look,
    this.letterbox = false,
  });

  final Duration start;
  final Duration end;

  /// Which file this range comes from. Null means the clip the project was
  /// opened on, so a sequence over one file carries no paths at all.
  final String? sourcePath;

  /// A still, held for [length] rather than played. It has no timeline of its
  /// own, so the encoder loops one frame and pads silence under it.
  final bool isPhoto;

  /// What the clip track calls this block. Null falls back to its timecode,
  /// which is all a stretch of the base clip needs.
  final String? label;

  /// This block's own level, multiplied into whatever the piece is set to.
  ///
  /// A piece cut from three sources is three recordings at three levels, and
  /// one level for all of them is one of them right and two wrong. 0 is
  /// silent, 1 is as recorded, above 1 is a boost.
  final double volume;

  /// This block's own grade. Null takes the piece's.
  ///
  /// Grading one stretch differently is the ordinary case, not the exception —
  /// footage from two cameras rarely matches, and a flashback is supposed to
  /// look unlike what surrounds it. Held per block so it can be set on the one
  /// you mean rather than on all of them.
  final String? look;

  /// Fit the whole frame inside the canvas and letterbox the rest, instead of
  /// filling the canvas and cropping whatever hangs over.
  ///
  /// One export has one canvas — a video cannot change shape partway through —
  /// so this is how a clip shot in a different ratio keeps its framing while
  /// the rest of the piece fills the frame.
  final bool letterbox;

  /// True when this block asks for nothing the piece does not already do, and
  /// can therefore ride the fast path.
  bool get isPlain => volume == 1 && look == null && !letterbox && !isPhoto;

  factory SourceSegment.fromJson(Map<String, dynamic> json) => SourceSegment(
    start: Duration(milliseconds: (json['start'] as num).toInt()),
    end: Duration(milliseconds: (json['end'] as num).toInt()),
    sourcePath: json['sourcePath'] as String?,
    isPhoto: json['isPhoto'] as bool? ?? false,
    label: json['label'] as String?,
    volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
    look: json['look'] as String?,
    letterbox: json['letterbox'] as bool? ?? false,
  );

  Duration get length {
    final span = end - start;
    return span.isNegative ? Duration.zero : span;
  }

  bool get isEmpty => length == Duration.zero;

  /// True when this range comes from the file the editor was opened on.
  bool get isBase => sourcePath == null;

  SourceSegment copyWith({
    Duration? start,
    Duration? end,
    String? sourcePath,
    bool? isPhoto,
    String? label,
    double? volume,
    String? look,
    bool? letterbox,
  }) => SourceSegment(
    start: start ?? this.start,
    end: end ?? this.end,
    sourcePath: sourcePath ?? this.sourcePath,
    isPhoto: isPhoto ?? this.isPhoto,
    label: label ?? this.label,
    volume: volume ?? this.volume,
    look: look ?? this.look,
    letterbox: letterbox ?? this.letterbox,
  );

  /// [copyWith] cannot clear a grade, because null means "unchanged" there.
  SourceSegment withLook(String? value) => SourceSegment(
    start: start,
    end: end,
    sourcePath: sourcePath,
    isPhoto: isPhoto,
    label: label,
    volume: volume,
    look: value,
    letterbox: letterbox,
  );

  Map<String, dynamic> toJson() => {
    'start': start.inMilliseconds,
    'end': end.inMilliseconds,
    'sourcePath': sourcePath,
    'isPhoto': isPhoto,
    'label': label,
    'volume': volume,
    'look': look,
    'letterbox': letterbox,
  };

  @override
  bool operator ==(Object other) =>
      other is SourceSegment &&
      other.start == start &&
      other.end == end &&
      other.sourcePath == sourcePath &&
      other.isPhoto == isPhoto &&
      other.label == label &&
      other.volume == volume &&
      other.look == look &&
      other.letterbox == letterbox;

  @override
  int get hashCode => Object.hash(
    start,
    end,
    sourcePath,
    isPhoto,
    label,
    volume,
    look,
    letterbox,
  );

  @override
  String toString() =>
      'SourceSegment(${sourcePath ?? 'base'} '
      '${start.inMilliseconds}–${end.inMilliseconds})';
}

/// Total runtime of [segments].
Duration sequenceDuration(List<SourceSegment> segments) =>
    segments.fold(Duration.zero, (total, s) => total + s.length);

/// Every distinct file a sequence draws on, base clip excluded, in the order
/// it first appears — which is the order the encoder declares its inputs.
List<String> sequenceSources(List<SourceSegment> segments) {
  final seen = <String>[];
  for (final segment in segments) {
    final path = segment.sourcePath;
    if (path != null && !seen.contains(path)) seen.add(path);
  }
  return seen;
}

/// Drop anything that would render as nothing.
///
/// Ranges that merely touch are deliberately left alone. Cutting a clip in
/// two produces exactly that — two halves that abut — and the whole point of
/// the cut is that they are now separate objects the user can select, move and
/// send to their own layer. Fusing them back would undo the edit.
List<SourceSegment> tidySequence(List<SourceSegment> segments) =>
    segments.where((s) => !s.isEmpty).toList();
