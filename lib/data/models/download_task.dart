import '../../core/utils/strings.dart';
import '../../core/utils/url_utils.dart';

enum DownloadStatus { queued, running, paused, completed, failed, canceled }

/// One transfer, from the moment it is enqueued until the file lands in the
/// library. Persisted, so a queue survives the app being killed mid-download.
class DownloadTask {
  DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    required this.source,
    required this.quality,
    required this.kind,
    required this.savePath,
    required this.createdAt,
    this.headers = const {},
    this.pageUrl,
    this.thumb = const [],
    this.status = DownloadStatus.queued,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.error,
    this.formatSelector,
    this.extractAudio = false,
    this.reportedProgress,
  });

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    id: json['id'] as String,
    url: json['url'] as String,
    // Sanitised on the way in, not just on the way out: records written
    // before titles were cleaned still sit in storage, and a lone
    // surrogate restored from disk crashes the list that renders it.
    title: Strings.safeTitle(json['title'] as String),
    source: json['source'] as String,
    quality: json['quality'] as String,
    kind: MediaKind.values.byName(json['kind'] as String),
    savePath: json['savePath'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    headers:
        (json['headers'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ) ??
        const {},
    pageUrl: json['pageUrl'] as String?,
    thumb: ((json['thumb'] as List?) ?? const [])
        .map((v) => (v as num).toInt())
        .toList(),
    // Anything caught mid-flight when the app died resumes as queued.
    status: switch (DownloadStatus.values.byName(json['status'] as String)) {
      DownloadStatus.running => DownloadStatus.queued,
      final other => other,
    },
    receivedBytes: (json['receivedBytes'] as num?)?.toInt() ?? 0,
    totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
    error: json['error'] as String?,
    formatSelector: json['formatSelector'] as String?,
    extractAudio: json['extractAudio'] as bool? ?? false,
  );

  final String id;

  /// Direct media URL being fetched.
  final String url;

  final String title;

  /// Uppercased source tag — 'YOUTUBE', or 'LINK' for a bare media URL.
  final String source;

  /// The rendition label the user picked.
  final String quality;

  final MediaKind kind;

  /// Final resting place once complete. The partial lives at `$savePath.part`.
  final String savePath;

  final DateTime createdAt;
  final Map<String, String> headers;
  final String? pageUrl;

  /// Placeholder gradient, stored as ARGB ints.
  final List<int> thumb;

  final DownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final String? error;

  /// A yt-dlp format selector. Present when the streams have to be picked and
  /// muxed rather than fetched with a plain GET.
  final String? formatSelector;

  /// Rip the audio out rather than keeping the video.
  final bool extractAudio;

  /// Progress as a fraction, when the engine reports a percentage rather than
  /// byte counts. yt-dlp does exactly that — it is muxing several streams, so
  /// "received of total" has no single meaning.
  final double? reportedProgress;

  /// yt-dlp owns this transfer, not the HTTP engine.
  bool get needsYtDlp => formatSelector != null || extractAudio;

  /// Only the HTTP engine can stop and resume mid-file; yt-dlp can only be
  /// abandoned, so the queue does not offer a pause it cannot honour.
  bool get canPause => !needsYtDlp;

  String get partPath => '$savePath.part';

  bool get isDone => status == DownloadStatus.completed;
  bool get isRunning => status == DownloadStatus.running;
  bool get isQueued => status == DownloadStatus.queued;
  bool get isPaused => status == DownloadStatus.paused;
  bool get isFailed => status == DownloadStatus.failed;
  bool get isActive => isRunning || isQueued || isPaused;

  /// Null while the server has not told us how big the file is — the queue
  /// shows an indeterminate bar rather than a lying percentage.
  double? get progress {
    if (reportedProgress != null) return reportedProgress!.clamp(0.0, 1.0);
    if (totalBytes <= 0) return null;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  /// True when the size on disk is meaningful enough to show.
  bool get hasByteCounts => !needsYtDlp && totalBytes > 0;

  int get remainingBytes =>
      totalBytes > receivedBytes ? totalBytes - receivedBytes : 0;

  DownloadTask copyWith({
    String? savePath,
    DownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    String? error,
    double? reportedProgress,
    bool clearError = false,
  }) => DownloadTask(
    id: id,
    url: url,
    title: title,
    source: source,
    quality: quality,
    kind: kind,
    savePath: savePath ?? this.savePath,
    createdAt: createdAt,
    headers: headers,
    pageUrl: pageUrl,
    thumb: thumb,
    status: status ?? this.status,
    receivedBytes: receivedBytes ?? this.receivedBytes,
    totalBytes: totalBytes ?? this.totalBytes,
    error: clearError ? null : (error ?? this.error),
    formatSelector: formatSelector,
    extractAudio: extractAudio,
    reportedProgress: reportedProgress ?? this.reportedProgress,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'title': title,
    'source': source,
    'quality': quality,
    'kind': kind.name,
    'savePath': savePath,
    'createdAt': createdAt.toIso8601String(),
    'headers': headers,
    'pageUrl': pageUrl,
    'thumb': thumb,
    'status': status.name,
    'receivedBytes': receivedBytes,
    'totalBytes': totalBytes,
    'error': error,
    'formatSelector': formatSelector,
    'extractAudio': extractAudio,
  };
}
