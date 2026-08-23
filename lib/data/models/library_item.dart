import '../../core/utils/strings.dart';
import '../../core/utils/url_utils.dart';

/// A file that actually exists on disk. Everything shown about it — size,
/// duration, poster — was read off the file or captured when it was saved.
class LibraryItem {
  const LibraryItem({
    required this.path,
    required this.title,
    required this.kind,
    required this.sizeBytes,
    required this.savedAt,
    this.source = 'LINK',
    this.sourceMono = '↓',
    this.durationSeconds,
    this.posterPath,
    this.thumb = const [],
    this.isEdited = false,
  });

  factory LibraryItem.fromJson(Map<String, dynamic> json) => LibraryItem(
    path: json['path'] as String,
    // See DownloadTask.fromJson: storage predates the sanitising, so it
    // is treated as untrusted input.
    title: Strings.safeTitle(json['title'] as String),
    kind: MediaKind.values.byName(json['kind'] as String),
    sizeBytes: (json['sizeBytes'] as num).toInt(),
    savedAt: DateTime.parse(json['savedAt'] as String),
    source: json['source'] as String? ?? 'LINK',
    sourceMono: json['sourceMono'] as String? ?? '↓',
    durationSeconds: (json['durationSeconds'] as num?)?.toInt(),
    posterPath: json['posterPath'] as String?,
    thumb: ((json['thumb'] as List?) ?? const [])
        .map((v) => (v as num).toInt())
        .toList(),
    isEdited: json['isEdited'] as bool? ?? false,
  );

  final String path;
  final String title;
  final MediaKind kind;
  final int sizeBytes;
  final DateTime savedAt;

  /// Uppercased source tag — 'YOUTUBE'.
  final String source;

  /// Monogram badge on the thumbnail — 'YT'.
  final String sourceMono;

  final int? durationSeconds;

  /// Cached frame grab; null until the thumbnailer has run (or for photos,
  /// where the file itself is the poster).
  final String? posterPath;

  /// Placeholder gradient, stored as ARGB ints.
  final List<int> thumb;

  /// Produced by the editor rather than downloaded.
  final bool isEdited;

  Duration? get duration =>
      durationSeconds == null ? null : Duration(seconds: durationSeconds!);

  bool get isPlayable => kind == MediaKind.video || kind == MediaKind.audio;

  LibraryItem copyWith({String? posterPath, int? durationSeconds}) =>
      LibraryItem(
        path: path,
        title: title,
        kind: kind,
        sizeBytes: sizeBytes,
        savedAt: savedAt,
        source: source,
        sourceMono: sourceMono,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        posterPath: posterPath ?? this.posterPath,
        thumb: thumb,
        isEdited: isEdited,
      );

  Map<String, dynamic> toJson() => {
    'path': path,
    'title': title,
    'kind': kind.name,
    'sizeBytes': sizeBytes,
    'savedAt': savedAt.toIso8601String(),
    'source': source,
    'sourceMono': sourceMono,
    'durationSeconds': durationSeconds,
    'posterPath': posterPath,
    'thumb': thumb,
    'isEdited': isEdited,
  };
}
