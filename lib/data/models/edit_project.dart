import 'cut_range.dart';
import 'edit_layer.dart';
import 'source_segment.dart';

/// The edit decision list: everything the tool rail can change, held as plain
/// values so it can be previewed live and handed to the encoder as one render.
///
/// The base clip is the one you opened; [layers] are everything added on top —
/// split panels, a camera picture-in-picture, a music bed. The base clip's own
/// level lives in [muted] and [volume], and every added layer carries its own,
/// so each source in the mix is set independently.
class EditProject {
  const EditProject({
    required this.sourcePath,
    required this.duration,
    this.trimStart = Duration.zero,
    Duration? trimEnd,
    this.ratio = '9:16',
    this.speed = 1.0,
    this.muted = false,
    this.volume = 1.0,
    this.overlayText,
    this.textX = 0.5,
    this.textY = 0.5,
    this.textScale = 1.0,
    this.overlayImagePath,
    this.imageX = 0.5,
    this.imageY = 0.28,
    this.imageScale = 0.35,
    this.look = 'Neutral',
    this.reversed = false,
    this.layers = const [],
    this.layout = CanvasLayout.single,
    this.cuts = const [],
    this.sequence = const [],
  }) : _trimEnd = trimEnd;

  final String sourcePath;

  /// Real runtime of the source, probed by the player.
  final Duration duration;

  final Duration trimStart;
  final Duration? _trimEnd;

  /// Export canvas — '9:16', '1:1', '4:5', '16:9'.
  final String ratio;

  /// 0.5×, 1×, 2× …
  final double speed;

  final bool muted;
  final double volume;

  final String? overlayText;

  /// Where the text sits, as a fraction of the canvas. 0.5,0.5 is dead centre;
  /// dragging it in the preview writes straight into these.
  final double textX;
  final double textY;

  /// Multiplier on the type size, so the same copy can be a caption or a title.
  final double textScale;

  /// A picked image composited over the video — a logo, a sticker, a meme.
  final String? overlayImagePath;
  final double imageX;
  final double imageY;

  /// Image width as a fraction of the canvas width.
  final double imageScale;

  /// Colour grade preset name.
  final String look;

  final bool reversed;

  /// Everything stacked on top of the base clip.
  final List<EditLayer> layers;

  /// How the visible layers are arranged.
  final CanvasLayout layout;

  /// Stretches taken out of the middle. The outer trim says where the piece
  /// starts and ends; these are bites out of what is between.
  final List<CutRange> cuts;

  /// An explicit running order, when the edit has outgrown trim-and-cut.
  ///
  /// Empty is the normal case and means "derive it": the piece is the trim
  /// with the cuts taken out, in source order. It fills in the moment
  /// something cannot be said that way — a moment repeated, a gap filled from
  /// its neighbours, a second video appended — and from then on it, not the
  /// cuts, is what renders.
  final List<SourceSegment> sequence;

  bool get hasSequence => sequence.isNotEmpty;

  /// True when any block grades itself, in which case grading moves into the
  /// per-block chains and the whole-piece grade steps aside — applying both
  /// would grade the graded blocks twice.
  bool get hasClipLooks => resolvedSequence.any((s) => s.look != null);

  /// True when the running order says nothing the trim does not already say:
  /// one unbroken stretch of the clip the project was opened on.
  ///
  /// The editor now always carries an explicit order — the timeline is a row
  /// of clips, and a row of one is the untouched file. Without this, opening
  /// a clip and exporting it straight back would re-encode instead of copy.
  bool get isTrivialSequence =>
      sequence.isEmpty ||
      (sequence.length == 1 &&
          sequence.first.isBase &&
          sequence.first.isPlain &&
          sequence.first.start == trimStart &&
          sequence.first.end == trimEnd);

  Duration get trimEnd => _trimEnd ?? duration;

  Duration get trimmedDuration {
    final span = trimEnd - trimStart;
    return span.isNegative ? Duration.zero : span;
  }

  /// The stretches of the base clip that survive trim and cuts.
  List<Segment> get segments => segmentsFor(cuts, trimStart, trimEnd);

  /// What actually gets rendered, in order — the explicit sequence when there
  /// is one, otherwise the surviving stretches of the base clip.
  List<SourceSegment> get resolvedSequence => hasSequence
      ? tidySequence(sequence)
      : [for (final s in segments) SourceSegment(start: s.start, end: s.end)];

  /// Every extra file the sequence pulls from, in input order.
  List<String> get extraSources => sequenceSources(resolvedSequence);

  /// Runtime of the kept material, before speed is applied.
  Duration get keptDuration => sequenceDuration(resolvedSequence);

  /// What the export actually lasts once speed is applied — and once the cuts
  /// have been taken out, which is the whole point of making them.
  Duration get outputDuration =>
      Duration(microseconds: (timelineDuration.inMicroseconds / speed).round());

  bool get hasText => overlayText != null && overlayText!.trim().isNotEmpty;

  bool get hasImage => overlayImagePath != null && overlayImagePath!.isNotEmpty;

  /// Layers that occupy a cell in the split grid.
  List<EditLayer> get panels =>
      layers.where((l) => l.role == LayerRole.panel).toList();

  /// Free-floating picture-in-picture layers.
  List<EditLayer> get overlays =>
      layers.where((l) => l.role == LayerRole.overlay).toList();

  /// Audio-only beds.
  List<EditLayer> get audioBeds =>
      layers.where((l) => l.role == LayerRole.audio).toList();

  bool get isMultiPanel => layout != CanvasLayout.single && panels.isNotEmpty;

  /// How long the finished piece runs: the base clip, or a layer that starts
  /// late and outlasts it.
  Duration get timelineDuration {
    var longest = keptDuration;
    for (final layer in layers) {
      if (layer.end > longest) longest = layer.end;
    }
    return longest;
  }

  /// True when nothing would change — export can then just copy the file.
  bool get isUntouched =>
      trimStart == Duration.zero &&
      trimEnd == duration &&
      speed == 1.0 &&
      !muted &&
      !reversed &&
      volume == 1.0 &&
      !hasText &&
      !hasImage &&
      cuts.isEmpty &&
      isTrivialSequence &&
      layers.isEmpty &&
      layout == CanvasLayout.single &&
      look == 'Neutral';

  /// Width/height for [ratio], scaled to a 1080-wide-equivalent canvas.
  (int, int) get canvas => switch (ratio) {
    '1:1' => (1080, 1080),
    '4:5' => (1080, 1350),
    '16:9' => (1920, 1080),
    _ => (1080, 1920),
  };

  EditProject copyWith({
    Duration? trimStart,
    Duration? trimEnd,
    String? ratio,
    double? speed,
    bool? muted,
    double? volume,
    String? overlayText,
    double? textX,
    double? textY,
    double? textScale,
    String? overlayImagePath,
    double? imageX,
    double? imageY,
    double? imageScale,
    String? look,
    bool? reversed,
    List<EditLayer>? layers,
    CanvasLayout? layout,
    List<CutRange>? cuts,
    List<SourceSegment>? sequence,
  }) => EditProject(
    sourcePath: sourcePath,
    duration: duration,
    trimStart: trimStart ?? this.trimStart,
    trimEnd: trimEnd ?? this.trimEnd,
    ratio: ratio ?? this.ratio,
    speed: speed ?? this.speed,
    muted: muted ?? this.muted,
    volume: volume ?? this.volume,
    overlayText: overlayText ?? this.overlayText,
    textX: textX ?? this.textX,
    textY: textY ?? this.textY,
    textScale: textScale ?? this.textScale,
    overlayImagePath: overlayImagePath ?? this.overlayImagePath,
    imageX: imageX ?? this.imageX,
    imageY: imageY ?? this.imageY,
    imageScale: imageScale ?? this.imageScale,
    look: look ?? this.look,
    reversed: reversed ?? this.reversed,
    layers: layers ?? this.layers,
    layout: layout ?? this.layout,
    cuts: cuts ?? this.cuts,
    sequence: sequence ?? this.sequence,
  );
}
