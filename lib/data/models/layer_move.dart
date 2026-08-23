/// How a layer gets from where it is to where the move sends it.
enum MoveStyle {
  /// Travels there over the length of the move.
  glide,

  /// Is simply there for the length of the move, and not before or after.
  jump,
}

/// A layer going somewhere, or becoming some size, between two times.
///
/// The alternative to this is cutting the layer into three and placing each
/// piece by hand, which is both laborious and wrong: the middle piece would
/// sit still rather than travel. A move says what changes, when, and whether
/// it stays changed — the four things anyone means by "and then it moves".
///
/// Times are in output time, the same clock the timeline is drawn on, because
/// that is the clock you watched it against when you decided where the move
/// should be.
class LayerMove {
  const LayerMove({
    required this.start,
    required this.end,
    required this.x,
    required this.y,
    required this.scale,
    this.style = MoveStyle.glide,
    this.andBack = true,
  });

  final Duration start;
  final Duration end;

  /// Where it is going, as a fraction of the canvas — the same space the
  /// layer's own placement lives in, so a move is just another position.
  final double x;
  final double y;

  /// How big it becomes, as a fraction of the canvas width.
  final double scale;

  final MoveStyle style;

  /// Come back to where it started when the move is over, rather than staying.
  final bool andBack;

  Duration get length {
    final span = end - start;
    return span.isNegative ? Duration.zero : span;
  }

  bool get isEmpty => length == Duration.zero;

  /// How far through the move [at] is, as 0–1 of the journey.
  ///
  /// Coming back makes the journey a there-and-back: out over the first half
  /// and home over the second, so the same range covers both legs rather than
  /// needing a second move to undo the first.
  double progressAt(Duration at) {
    if (isEmpty) return 0;
    final through = ((at - start).inMicroseconds / length.inMicroseconds).clamp(
      0.0,
      1.0,
    );

    if (style == MoveStyle.jump) {
      // A jump is all-or-nothing: it is there for the range and not outside
      // it, and if it is not coming back it stays once the range starts.
      if (at < start) return 0;
      if (!andBack) return 1;
      return at < end ? 1 : 0;
    }

    if (!andBack) return through;
    return through <= 0.5 ? through * 2 : (1 - through) * 2;
  }

  /// True once [at] is past the move and the move does not undo itself, in
  /// which case the layer stays where it was put.
  bool holdsAfter(Duration at) => !andBack && at >= end;

  factory LayerMove.fromJson(Map<String, dynamic> json) => LayerMove(
    start: Duration(milliseconds: (json['start'] as num?)?.toInt() ?? 0),
    end: Duration(milliseconds: (json['end'] as num?)?.toInt() ?? 0),
    x: (json['x'] as num?)?.toDouble() ?? 0.5,
    y: (json['y'] as num?)?.toDouble() ?? 0.5,
    scale: (json['scale'] as num?)?.toDouble() ?? 0.34,
    style: MoveStyle.values.firstWhere(
      (s) => s.name == json['style'],
      orElse: () => MoveStyle.glide,
    ),
    andBack: json['andBack'] as bool? ?? true,
  );

  Map<String, dynamic> toJson() => {
    'start': start.inMilliseconds,
    'end': end.inMilliseconds,
    'x': x,
    'y': y,
    'scale': scale,
    'style': style.name,
    'andBack': andBack,
  };

  LayerMove copyWith({
    Duration? start,
    Duration? end,
    double? x,
    double? y,
    double? scale,
    MoveStyle? style,
    bool? andBack,
  }) => LayerMove(
    start: start ?? this.start,
    end: end ?? this.end,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    style: style ?? this.style,
    andBack: andBack ?? this.andBack,
  );

  @override
  bool operator ==(Object other) =>
      other is LayerMove &&
      other.start == start &&
      other.end == end &&
      other.x == x &&
      other.y == y &&
      other.scale == scale &&
      other.style == style &&
      other.andBack == andBack;

  @override
  int get hashCode => Object.hash(start, end, x, y, scale, style, andBack);
}

/// Where a layer sits at a moment, once its moves have had their say.
///
/// Moves are applied in order, each starting from what the ones before it
/// left behind, so two moves over the same layer read as one continuous piece
/// of choreography rather than fighting each other.
({double x, double y, double scale}) resolvePlacement({
  required Duration at,
  required List<LayerMove> moves,
  required double x,
  required double y,
  required double scale,
}) {
  var atX = x;
  var atY = y;
  var atScale = scale;

  for (final move in moves) {
    if (move.isEmpty || at < move.start) continue;

    final progress = move.progressAt(at);
    if (progress == 0 && !move.holdsAfter(at)) continue;

    final target = move.holdsAfter(at) ? 1.0 : progress;
    atX = atX + (move.x - atX) * target;
    atY = atY + (move.y - atY) * target;
    atScale = atScale + (move.scale - atScale) * target;
  }

  return (x: atX, y: atY, scale: atScale);
}
