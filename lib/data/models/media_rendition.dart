import '../../core/utils/url_utils.dart';

/// One downloadable version of a piece of media — the '1080p' or 'MP3' behind
/// a quality chip. A resolver returns several; the user picks one.
class MediaRendition {
  const MediaRendition({
    required this.label,
    required this.url,
    required this.kind,
    this.mimeType,
    this.sizeBytes,
    this.width,
    this.height,
    this.headers = const {},
    this.formatSelector,
    this.extractAudio = false,
  });

  factory MediaRendition.fromJson(Map<String, dynamic> json) => MediaRendition(
    label: (json['label'] ?? json['quality'] ?? 'Original').toString(),
    url: (json['url'] ?? '').toString(),
    kind: switch ((json['kind'] ?? json['type'] ?? '').toString()) {
      'video' => MediaKind.video,
      'photo' || 'image' => MediaKind.photo,
      'audio' => MediaKind.audio,
      _ => UrlUtils.kindFromMimeType(json['mimeType'] as String?),
    },
    mimeType: json['mimeType'] as String?,
    sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    headers:
        (json['headers'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ) ??
        const {},
    formatSelector: json['formatSelector'] as String?,
    extractAudio: json['extractAudio'] as bool? ?? false,
  );

  /// Chip text — '1080p', '4K', 'MP3', 'Original'.
  final String label;

  /// Direct media URL for this rendition.
  final String url;

  final MediaKind kind;
  final String? mimeType;

  /// Null when the server would not say; the queue then shows received bytes
  /// only and the bar runs indeterminate.
  final int? sizeBytes;

  final int? width;
  final int? height;

  /// Some CDNs require the referer that the resolver saw.
  final Map<String, String> headers;

  /// A yt-dlp format selector. When present the bytes cannot be fetched with a
  /// plain GET — the streams have to be picked and muxed by yt-dlp itself, so
  /// the transfer takes that path instead.
  final String? formatSelector;

  /// Rip the audio out rather than keeping the video.
  final bool extractAudio;

  bool get isKnownSize => sizeBytes != null && sizeBytes! > 0;

  /// True when this rendition must go through yt-dlp rather than HTTP.
  bool get needsYtDlp => formatSelector != null || extractAudio;
}
