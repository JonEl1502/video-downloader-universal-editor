import '../../core/utils/strings.dart';
import 'edit_layer.dart';
import 'source_segment.dart';

/// An edit in progress, written down so it can be picked up again.
///
/// Deliberately not the whole [EditProject]: this stores the *decisions* — the
/// running order, what is stacked on it, the grade, the canvas — and nothing
/// derived. Durations, filmstrips and players are all read back off the files
/// when the edit reopens, because a stored duration that disagrees with the
/// file on disk is worse than no stored duration at all.
class SavedProject {
  const SavedProject({
    required this.itemPath,
    required this.title,
    required this.updatedAt,
    required this.clips,
    this.layers = const [],
    this.look = 'Neutral',
    this.ratio = '9:16',
    this.speed = 1.0,
    this.muted = false,
    this.volume = 1.0,
    this.reversed = false,
    this.layoutName = 'single',
    this.overlayText,
    this.textX = 0.5,
    this.textY = 0.5,
    this.textScale = 1.0,
    this.overlayImagePath,
    this.imageX = 0.5,
    this.imageY = 0.28,
    this.imageScale = 0.35,
    this.playhead = Duration.zero,
  });

  /// The file the edit was opened on. One project per source, which is how a
  /// reopened clip finds its own edit without anyone having to name it.
  final String itemPath;

  final String title;
  final DateTime updatedAt;

  final List<SourceSegment> clips;
  final List<EditLayer> layers;

  final String look;
  final String ratio;
  final double speed;
  final bool muted;
  final double volume;
  final bool reversed;

  /// Stored by name rather than index so reordering the enum cannot silently
  /// turn every saved 4-up into a 2-across.
  final String layoutName;

  final String? overlayText;
  final double textX;
  final double textY;
  final double textScale;

  final String? overlayImagePath;
  final double imageX;
  final double imageY;
  final double imageScale;

  /// Where the playhead stood, so reopening lands on the frame you left.
  final Duration playhead;

  /// How long the piece runs, for the projects list.
  Duration get duration => sequenceDuration(clips);

  factory SavedProject.fromJson(Map<String, dynamic> json) => SavedProject(
    itemPath: json['itemPath'] as String,
    title: Strings.safeTitle(json['title'] as String? ?? 'Untitled'),
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime(2020),
    clips: ((json['clips'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => SourceSegment.fromJson(Map<String, dynamic>.from(m)))
        .toList(),
    layers: ((json['layers'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => EditLayer.fromJson(Map<String, dynamic>.from(m)))
        .toList(),
    look: json['look'] as String? ?? 'Neutral',
    ratio: json['ratio'] as String? ?? '9:16',
    speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
    muted: json['muted'] as bool? ?? false,
    volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
    reversed: json['reversed'] as bool? ?? false,
    layoutName: json['layout'] as String? ?? 'single',
    overlayText: json['overlayText'] as String?,
    textX: (json['textX'] as num?)?.toDouble() ?? 0.5,
    textY: (json['textY'] as num?)?.toDouble() ?? 0.5,
    textScale: (json['textScale'] as num?)?.toDouble() ?? 1.0,
    overlayImagePath: json['overlayImagePath'] as String?,
    imageX: (json['imageX'] as num?)?.toDouble() ?? 0.5,
    imageY: (json['imageY'] as num?)?.toDouble() ?? 0.28,
    imageScale: (json['imageScale'] as num?)?.toDouble() ?? 0.35,
    playhead: Duration(milliseconds: (json['playhead'] as num?)?.toInt() ?? 0),
  );

  Map<String, dynamic> toJson() => {
    'itemPath': itemPath,
    'title': title,
    'updatedAt': updatedAt.toIso8601String(),
    'clips': clips.map((c) => c.toJson()).toList(),
    'layers': layers.map((l) => l.toJson()).toList(),
    'look': look,
    'ratio': ratio,
    'speed': speed,
    'muted': muted,
    'volume': volume,
    'reversed': reversed,
    'layout': layoutName,
    'overlayText': overlayText,
    'textX': textX,
    'textY': textY,
    'textScale': textScale,
    'overlayImagePath': overlayImagePath,
    'imageX': imageX,
    'imageY': imageY,
    'imageScale': imageScale,
    'playhead': playhead.inMilliseconds,
  };

  /// True when there is nothing here worth reopening — one untouched clip and
  /// nothing on top of it. Saving those would fill the list with every video
  /// the user ever glanced at in the editor.
  bool get isWorthKeeping {
    if (layers.isNotEmpty) return true;
    if (clips.length > 1) return true;
    if (overlayText != null || overlayImagePath != null) return true;
    if (look != 'Neutral' || speed != 1.0 || reversed || muted) return true;
    if (clips.length == 1 && !clips.first.isPlain) return true;
    return false;
  }
}
