import 'package:extractor/extractor.dart' as ytdlp;

import '../../data/models/media_rendition.dart';
import '../services/ytdlp_service.dart';
import '../utils/strings.dart';
import '../utils/url_utils.dart';
import 'html_extractor.dart';

/// Turns yt-dlp's format list into the renditions the intake card offers.
///
/// yt-dlp reports every stream a site has, which for YouTube means dozens of
/// near-duplicates and video-only tracks. What the user wants is one chip per
/// resolution, so this keeps the best stream at each height and adds the two
/// choices that are really about intent: the best available, and audio only.
class YtDlpExtractor {
  static final YtDlpExtractor _instance = YtDlpExtractor._internal();
  factory YtDlpExtractor() => _instance;
  YtDlpExtractor._internal();

  final YtDlpService _ytdlp = YtDlpService();

  Future<bool> get isAvailable => _ytdlp.isAvailable;

  /// Why the last extraction came back empty, if it said.
  String? get lastError => _ytdlp.lastError;

  Future<PageMedia> extract(Uri uri) async {
    final info = await _ytdlp.info(uri.toString());
    if (info == null) return const PageMedia(renditions: []);

    final renditions = <MediaRendition>[
      const MediaRendition(
        label: 'Best',
        // Empty because yt-dlp resolves the stream itself at download time.
        url: '',
        kind: MediaKind.video,
        formatSelector: 'bestvideo+bestaudio/best',
      ),
      ..._byHeight(info),
      const MediaRendition(
        label: 'MP3',
        url: '',
        kind: MediaKind.audio,
        extractAudio: true,
      ),
    ];

    return PageMedia(
      renditions: renditions,
      title: _title(info, uri),
      posterUrl: info.thumbnail,
      durationSeconds: info.duration,
    );
  }

  /// One rendition per resolution, tallest first.
  List<MediaRendition> _byHeight(ytdlp.VideoInfo info) {
    final best = <int, ytdlp.VideoFormat>{};

    for (final format in info.formats ?? const <ytdlp.VideoFormat?>[]) {
      if (format == null) continue;
      final height = format.height;
      if (height == null || height <= 0) continue;
      if (format.vcodec == null || format.vcodec == 'none') continue;

      final incumbent = best[height];
      if (incumbent == null || (format.tbr ?? 0) > (incumbent.tbr ?? 0)) {
        best[height] = format;
      }
    }

    final heights = best.keys.toList()..sort((a, b) => b.compareTo(a));

    return heights.map((height) {
      final format = best[height]!;
      final id = format.formatId;
      // A video-only stream needs audio muxed back in; one that already
      // carries sound can be taken as it is.
      final hasAudio = format.acodec != null && format.acodec != 'none';
      final selector = id == null
          ? 'bestvideo[height<=$height]+bestaudio/best[height<=$height]'
          : hasAudio
          ? '$id/best[height<=$height]'
          : '$id+bestaudio/best[height<=$height]';

      return MediaRendition(
        label: '${height}p',
        url: '',
        kind: MediaKind.video,
        mimeType: format.ext == null ? null : 'video/${format.ext}',
        sizeBytes: (format.filesize ?? 0) > 0 ? format.filesize : null,
        width: format.width,
        height: height,
        formatSelector: selector,
      );
    }).toList();
  }

  String _title(ytdlp.VideoInfo info, Uri uri) {
    final title = info.title?.trim();
    if (title == null || title.isEmpty) return UrlUtils.titleFromUrl(uri);
    return Strings.safeTitle(title);
  }
}
