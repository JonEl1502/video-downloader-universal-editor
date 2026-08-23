import '../../core/utils/url_utils.dart';
import 'layer_move.dart';

/// What a layer is doing on the canvas.
enum LayerRole {
  /// A cell in the split grid.
  panel,

  /// A free-floating picture-in-picture the user drags — a camera reaction,
  /// a second angle.
  overlay,

  /// Heard, not seen: a music bed or a voiceover.
  audio,
}

/// One source on the timeline.
///
/// Every video, camera clip and audio bed is one of these. They all carry
/// their own trim, their own start offset, and — the part that makes a mix
/// work — their own level, so the bed can sit under the dialogue instead of
/// fighting it.
class EditLayer {
  const EditLayer({
    required this.id,
    required this.sourcePath,
    required this.kind,
    required this.role,
    required this.label,
    required this.sourceDuration,
    this.offset = Duration.zero,
    this.trimStart = Duration.zero,
    Duration? trimEnd,
    this.x = 0.72,
    this.y = 0.26,
    this.scale = 0.34,
    this.muted = false,
    this.volume = 1.0,
    this.isCamera = false,
    this.fill = false,
    this.look,
    this.moves = const [],
  }) : _trimEnd = trimEnd;

  final String id;
  final String sourcePath;
  final MediaKind kind;
  final LayerRole role;

  /// Shown on this layer's timeline bar.
  final String label;

  /// Full runtime of the file behind this layer.
  final Duration sourceDuration;

  /// Where this layer starts on the master timeline. Dragging its bar
  /// sideways writes here.
  final Duration offset;

  final Duration trimStart;
  final Duration? _trimEnd;

  /// Overlay placement, as a fraction of the canvas. Ignored for panels.
  final double x;
  final double y;

  /// Overlay width as a fraction of canvas width.
  final double scale;

  /// This layer's own audio, independent of every other layer.
  final bool muted;
  final double volume;

  /// Recorded in-app rather than picked, which is worth knowing when the
  /// timeline labels it.
  final bool isCamera;

  /// Fill the cell and crop the overflow instead of fitting whole. A tall clip
  /// fitted into a wide half-height cell ends up tiny, and sometimes filling
  /// is what you actually wanted.
  final bool fill;

  /// This layer's own grade. Null takes the piece's.
  final String? look;

  /// Where it goes and what size it becomes, and when. Empty is a layer that
  /// stays put, which is most of them.
  final List<LayerMove> moves;

  /// Where this layer sits at [at] in the finished piece.
  ({double x, double y, double scale}) placementAt(Duration at) =>
      resolvePlacement(at: at, moves: moves, x: x, y: y, scale: scale);

  factory EditLayer.fromJson(Map<String, dynamic> json) => EditLayer(
    id: json['id'] as String,
    sourcePath: json['sourcePath'] as String,
    kind: MediaKind.values.byName(json['kind'] as String),
    role: LayerRole.values.byName(json['role'] as String),
    label: json['label'] as String? ?? '',
    sourceDuration: Duration(
      milliseconds: (json['sourceDuration'] as num?)?.toInt() ?? 0,
    ),
    offset: Duration(milliseconds: (json['offset'] as num?)?.toInt() ?? 0),
    trimStart: Duration(
      milliseconds: (json['trimStart'] as num?)?.toInt() ?? 0,
    ),
    trimEnd: json['trimEnd'] == null
        ? null
        : Duration(milliseconds: (json['trimEnd'] as num).toInt()),
    x: (json['x'] as num?)?.toDouble() ?? 0.72,
    y: (json['y'] as num?)?.toDouble() ?? 0.26,
    scale: (json['scale'] as num?)?.toDouble() ?? 0.34,
    muted: json['muted'] as bool? ?? false,
    volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
    isCamera: json['isCamera'] as bool? ?? false,
    fill: json['fill'] as bool? ?? false,
    look: json['look'] as String?,
    moves: ((json['moves'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => LayerMove.fromJson(Map<String, dynamic>.from(m)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourcePath': sourcePath,
    'kind': kind.name,
    'role': role.name,
    'label': label,
    'sourceDuration': sourceDuration.inMilliseconds,
    'offset': offset.inMilliseconds,
    'trimStart': trimStart.inMilliseconds,
    'trimEnd': _trimEnd?.inMilliseconds,
    'x': x,
    'y': y,
    'scale': scale,
    'muted': muted,
    'volume': volume,
    'isCamera': isCamera,
    'fill': fill,
    'look': look,
    'moves': moves.map((m) => m.toJson()).toList(),
  };

  Duration get trimEnd => _trimEnd ?? sourceDuration;

  Duration get trimmedDuration {
    final span = trimEnd - trimStart;
    return span.isNegative ? Duration.zero : span;
  }

  /// When this layer stops on the master timeline.
  Duration get end => offset + trimmedDuration;

  bool get hasVideo => kind == MediaKind.video;

  bool get isAudible => !muted && volume > 0 && kind != MediaKind.photo;

  EditLayer copyWith({
    LayerRole? role,
    String? label,
    Duration? offset,
    Duration? trimStart,
    Duration? trimEnd,
    double? x,
    double? y,
    double? scale,
    bool? muted,
    double? volume,
    bool? fill,
    String? look,
    List<LayerMove>? moves,
  }) => EditLayer(
    id: id,
    sourcePath: sourcePath,
    kind: kind,
    role: role ?? this.role,
    label: label ?? this.label,
    sourceDuration: sourceDuration,
    offset: offset ?? this.offset,
    trimStart: trimStart ?? this.trimStart,
    trimEnd: trimEnd ?? this.trimEnd,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    muted: muted ?? this.muted,
    volume: volume ?? this.volume,
    isCamera: isCamera,
    fill: fill ?? this.fill,
    look: look ?? this.look,
    moves: moves ?? this.moves,
  );

  /// [copyWith] cannot clear a grade, because null means "unchanged" there.
  EditLayer withLook(String? value) => EditLayer(
    id: id,
    sourcePath: sourcePath,
    kind: kind,
    role: role,
    label: label,
    sourceDuration: sourceDuration,
    offset: offset,
    trimStart: trimStart,
    trimEnd: trimEnd,
    x: x,
    y: y,
    scale: scale,
    muted: muted,
    volume: volume,
    isCamera: isCamera,
    fill: fill,
    look: value,
    moves: moves,
  );
}

/// How the visible layers are arranged on the canvas.
enum CanvasLayout {
  single,
  sideBySide,
  stacked,
  triptych,
  quad;

  /// Panels this layout can hold.
  int get panelCount => switch (this) {
    CanvasLayout.single => 1,
    CanvasLayout.sideBySide || CanvasLayout.stacked => 2,
    CanvasLayout.triptych => 3,
    CanvasLayout.quad => 4,
  };

  String get label => switch (this) {
    CanvasLayout.single => 'Full',
    CanvasLayout.sideBySide => '2 across',
    CanvasLayout.stacked => '2 down',
    CanvasLayout.triptych => '3 up',
    CanvasLayout.quad => '4 up',
  };

  /// Where each panel sits, as fractions of the canvas: left, top, width,
  /// height. The preview lays cells out with these and the encoder positions
  /// its overlays with them, so the two cannot disagree.
  List<(double, double, double, double)> get cells => switch (this) {
    CanvasLayout.single => const [(0, 0, 1, 1)],
    CanvasLayout.sideBySide => const [(0, 0, 0.5, 1), (0.5, 0, 0.5, 1)],
    CanvasLayout.stacked => const [(0, 0, 1, 0.5), (0, 0.5, 1, 0.5)],
    // One wide across the top, two beneath it.
    CanvasLayout.triptych => const [
      (0, 0, 1, 0.5),
      (0, 0.5, 0.5, 0.5),
      (0.5, 0.5, 0.5, 0.5),
    ],
    CanvasLayout.quad => const [
      (0, 0, 0.5, 0.5),
      (0.5, 0, 0.5, 0.5),
      (0, 0.5, 0.5, 0.5),
      (0.5, 0.5, 0.5, 0.5),
    ],
  };
}
