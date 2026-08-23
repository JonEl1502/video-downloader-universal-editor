import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../../data/models/media_rendition.dart';
import '../utils/strings.dart';
import '../utils/url_utils.dart';
import 'html_extractor.dart';

/// YouTube, resolved in pure Dart.
///
/// This runs before yt-dlp on purpose: it is a few HTTP calls rather than a
/// Python runtime unpacking itself, and it works on every platform. What it
/// cannot do is exceed 720p — above that YouTube only serves video and audio
/// as separate tracks, and muxing them is yt-dlp's job. So this covers the
/// common case fast and hands the rest over.
class YoutubeExtractor {
  static final YoutubeExtractor _instance = YoutubeExtractor._internal();
  factory YoutubeExtractor() => _instance;
  YoutubeExtractor._internal();

  static bool handles(Uri uri) {
    final host = UrlUtils.host(uri);
    return host == 'youtube.com' ||
        host == 'youtu.be' ||
        host.endsWith('.youtube.com');
  }

  /// Pull the eleven-character video id out of any of YouTube's URL shapes.
  ///
  /// The package's own parser rejects `/shorts/…` outright, and it throws an
  /// [ArgumentError] rather than returning null — so the id is extracted here
  /// and handed over already clean. Share links also carry tracking query
  /// parameters (`?si=…`) that must not end up in the id.
  static String? videoId(Uri uri) {
    final host = UrlUtils.host(uri);
    final segments = uri.pathSegments
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    // youtu.be/<id>
    if (host == 'youtu.be' && segments.isNotEmpty) {
      return _valid(segments.first);
    }

    // youtube.com/watch?v=<id>
    final query = uri.queryParameters['v'];
    if (query != null) return _valid(query);

    // youtube.com/shorts/<id>, /embed/<id>, /live/<id>, /v/<id>
    const prefixes = {'shorts', 'embed', 'live', 'v'};
    for (var i = 0; i < segments.length - 1; i++) {
      if (prefixes.contains(segments[i])) return _valid(segments[i + 1]);
    }

    return null;
  }

  /// YouTube ids are exactly eleven characters of an unreserved alphabet.
  static String? _valid(String candidate) {
    final id = candidate.split('?').first.split('&').first;
    return RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id) ? id : null;
  }

  Future<PageMedia> extract(Uri uri) async {
    final id = videoId(uri);
    if (id == null) return const PageMedia(renditions: []);

    final client = yt.YoutubeExplode();
    try {
      final video = await client.videos.get(id);
      final manifest = await client.videos.streamsClient.getManifest(video.id);

      final renditions = <MediaRendition>[];
      final seen = <String>{};

      // Muxed first: one file with picture and sound, downloadable as-is.
      final muxed = manifest.muxed.toList()
        ..sort(
          (a, b) =>
              b.videoResolution.height.compareTo(a.videoResolution.height),
        );

      for (final stream in muxed) {
        final label = '${stream.videoResolution.height}p';
        if (!seen.add(label)) continue;
        renditions.add(
          MediaRendition(
            label: label,
            url: stream.url.toString(),
            kind: MediaKind.video,
            mimeType: 'video/${stream.container.name}',
            sizeBytes: stream.size.totalBytes,
            width: stream.videoResolution.width,
            height: stream.videoResolution.height,
          ),
        );
      }

      // Best audio-only track, for saving the sound alone.
      final audio = manifest.audioOnly.toList()
        ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
      if (audio.isNotEmpty) {
        final best = audio.first;
        renditions.add(
          MediaRendition(
            label: 'Audio',
            url: best.url.toString(),
            kind: MediaKind.audio,
            mimeType: 'audio/${best.container.name}',
            sizeBytes: best.size.totalBytes,
          ),
        );
      }

      if (renditions.isEmpty) return const PageMedia(renditions: []);

      return PageMedia(
        renditions: renditions,
        title: Strings.safeTitle(video.title),
        posterUrl: video.thumbnails.highResUrl,
        durationSeconds: video.duration?.inSeconds,
      );
    } catch (_) {
      // A cipher change, an age gate, a private video — yt-dlp gets a turn.
      // Deliberately catching Error as well as Exception: this package throws
      // ArgumentError for input it dislikes, and a dead link must never take
      // the whole resolve down with it.
      return const PageMedia(renditions: []);
    } finally {
      client.close();
    }
  }
}
