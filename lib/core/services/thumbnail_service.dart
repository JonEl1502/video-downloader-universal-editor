import 'dart:io';

import 'package:video_thumbnail/video_thumbnail.dart';

import '../utils/url_utils.dart';
import 'file_service.dart';

/// Produces the poster for a saved item.
///
/// Photos are their own poster. Videos get one real frame grabbed and cached
/// next to the media; anything that fails falls back to the designed gradient,
/// which is why a missing poster never looks like a broken tile.
class ThumbnailService {
  static final ThumbnailService _instance = ThumbnailService._internal();
  factory ThumbnailService() => _instance;
  ThumbnailService._internal();

  final FileService _files = FileService();

  /// Files the platform thumbnailer could not open.
  ///
  /// Some containers Android simply refuses, and a zero-length or truncated
  /// download refuses too. Without this, every library refresh retries every
  /// one of them — decoding work that has already failed, on the frame the
  /// app is trying to draw.
  final Set<String> _unreadable = {};

  /// Frames are taken a beat in — the first frame of a video is very often
  /// black or a fade-up.
  static const int _grabAtMs = 1000;

  /// Returns a path to a poster image for [path], or null if none could be
  /// made. Cached: a second call for the same file does no work.
  Future<String?> posterFor(String path, MediaKind kind) async {
    if (kind == MediaKind.photo) return path;
    if (kind != MediaKind.video) return null;

    if (_unreadable.contains(path)) return null;

    final source = File(path);
    if (!await source.exists()) return null;

    final length = await source.length();
    // A zero-length file is a download that never landed; there is no frame
    // in it to find.
    if (length == 0) {
      _unreadable.add(path);
      return null;
    }

    final key = _cacheKey(path, length);
    final cached = _files.posterPath(key);
    if (await File(cached).exists()) return cached;

    try {
      final generated = await VideoThumbnail.thumbnailFile(
        video: path,
        thumbnailPath: cached,
        imageFormat: ImageFormat.JPEG,
        timeMs: _grabAtMs,
        maxWidth: 512,
        quality: 70,
      );
      if (generated == null || !await File(generated).exists()) {
        _unreadable.add(path);
        return null;
      }
      return generated;
    } on Exception {
      // Codec the platform thumbnailer will not open — the gradient stands in,
      // and this file is not asked about again.
      _unreadable.add(path);
      return null;
    }
  }

  /// Frames spread evenly across [duration], for the trim track.
  ///
  /// A trim handle over a grey bar is a guess; over actual frames it is a
  /// decision. These are cached like posters, so scrubbing back into a clip
  /// you have opened before costs nothing.
  Future<List<String>> filmstrip(
    String path,
    Duration duration, {
    int frames = 8,
  }) async {
    if (_unreadable.contains(path)) return const [];

    final source = File(path);
    if (!await source.exists() || duration <= Duration.zero) return const [];

    final length = await source.length();
    if (length == 0) {
      _unreadable.add(path);
      return const [];
    }
    final total = duration.inMilliseconds;
    final results = <String>[];

    for (var i = 0; i < frames; i++) {
      // Sample from the middle of each slice rather than its edge, so the
      // first frame is not the usual black fade-up.
      final at = (total * (i + 0.5) / frames).round();
      final cached = _files.posterPath('${_cacheKey(path, length)}_f$i');

      if (await File(cached).exists()) {
        results.add(cached);
        continue;
      }
      try {
        final generated = await VideoThumbnail.thumbnailFile(
          video: path,
          thumbnailPath: cached,
          imageFormat: ImageFormat.JPEG,
          timeMs: at,
          maxWidth: 160,
          quality: 55,
        );
        if (generated != null && await File(generated).exists()) {
          results.add(generated);
        }
      } on Exception {
        // A codec the platform thumbnailer will not open just yields fewer
        // frames; the track falls back to plain blocks.
        if (results.isEmpty) _unreadable.add(path);
        break;
      }
    }
    return results;
  }

  Future<void> evict(String path) async {
    _unreadable.remove(path);
    final file = File(path);
    if (!await file.exists()) return;
    final poster = _files.posterPath(_cacheKey(path, await file.length()));
    await _files.delete(poster);
  }

  /// Path plus length, so re-saving under the same name re-grabs the frame.
  String _cacheKey(String path, int length) =>
      '${path.hashCode.toUnsigned(32).toRadixString(16)}_$length';
}
