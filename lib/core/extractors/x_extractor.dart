import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../../data/models/media_rendition.dart';
import '../services/http_service.dart';
import '../utils/strings.dart';
import '../utils/url_utils.dart';
import 'html_extractor.dart';

/// Reads a public post on X through the syndication endpoint — the same public
/// API that renders embedded tweets on any website.
///
/// It only ever sees what an embed would: public posts. Anything behind a
/// login, an age gate or a protected account returns nothing here, and no
/// attempt is made to work around that.
class XExtractor {
  static final XExtractor _instance = XExtractor._internal();
  factory XExtractor() => _instance;
  XExtractor._internal();

  final HttpService _http = HttpService();

  static const String _endpoint =
      'https://cdn.syndication.twimg.com/tweet-result';

  static bool handles(Uri uri) {
    final host = UrlUtils.host(uri);
    final isX = host == 'x.com' || host == 'twitter.com';
    return isX && _postId(uri) != null;
  }

  /// The numeric id out of `/user/status/<id>`.
  static String? _postId(Uri uri) {
    final segments = uri.pathSegments;
    final index = segments.indexWhere((s) => s == 'status' || s == 'statuses');
    if (index < 0 || index + 1 >= segments.length) return null;
    final id = segments[index + 1].split('?').first;
    return RegExp(r'^\d+$').hasMatch(id) ? id : null;
  }

  Future<PageMedia> extract(Uri uri) async {
    final id = _postId(uri);
    if (id == null) return const PageMedia(renditions: []);

    final Response<dynamic> response;
    try {
      response = await _http.client.get<dynamic>(
        _endpoint,
        queryParameters: {'id': id, 'lang': 'en', 'token': _token(id)},
        options: Options(headers: {'Accept': 'application/json'}),
      );
    } catch (_) {
      return const PageMedia(renditions: []);
    }

    final body = response.data;
    if (response.statusCode != 200 || body is! Map) {
      return const PageMedia(renditions: []);
    }

    final renditions = <MediaRendition>[];
    final seen = <String>{};

    void addVideo(String? url, int? bitrate, String? contentType) {
      if (url == null || url.isEmpty || !seen.add(url)) return;
      // HLS manifests need a muxer the app does not carry; take the MP4s.
      if (url.contains('.m3u8')) return;
      renditions.add(
        MediaRendition(
          label: _label(url, bitrate),
          url: url,
          kind: MediaKind.video,
          mimeType: contentType ?? 'video/mp4',
          height: _dimensions(url)?.$2,
          width: _dimensions(url)?.$1,
        ),
      );
    }

    // Newer shape: a single `video` object with `variants`.
    final video = body['video'];
    if (video is Map) {
      for (final variant in (video['variants'] as List?) ?? const []) {
        if (variant is! Map) continue;
        addVideo(
          (variant['src'] ?? variant['url']) as String?,
          (variant['bitrate'] as num?)?.toInt(),
          (variant['type'] ?? variant['content_type']) as String?,
        );
      }
    }

    // Older shape: per-attachment `mediaDetails`.
    for (final media in (body['mediaDetails'] as List?) ?? const []) {
      if (media is! Map) continue;
      final info = media['video_info'];
      if (info is Map) {
        for (final variant in (info['variants'] as List?) ?? const []) {
          if (variant is! Map) continue;
          addVideo(
            variant['url'] as String?,
            (variant['bitrate'] as num?)?.toInt(),
            variant['content_type'] as String?,
          );
        }
      }
      if (media['type'] == 'photo') {
        final url = media['media_url_https'] as String?;
        if (url != null && seen.add(url)) {
          renditions.add(
            MediaRendition(
              label: 'Image',
              url: '$url?name=orig',
              kind: MediaKind.photo,
              mimeType: 'image/jpeg',
            ),
          );
        }
      }
    }

    // Best first, so the default pick is the highest quality on offer.
    renditions.sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));

    final text = (body['text'] as String?)?.trim();
    final author = (body['user'] as Map?)?['name'] as String?;

    return PageMedia(
      renditions: renditions,
      title: _title(text, author),
      posterUrl: video is Map ? video['poster'] as String? : null,
      durationSeconds: video is Map
          ? ((video['durationMs'] as num?)?.toInt() ?? 0) ~/ 1000
          : null,
    );
  }

  /// '720p' from the size in the path, or the bitrate when there is none.
  String _label(String url, int? bitrate) {
    final size = _dimensions(url);
    if (size != null) return '${size.$2}p';
    if (bitrate != null && bitrate > 0) return '${(bitrate / 1000).round()}k';
    return 'Video';
  }

  /// X puts the rendition size in the path: `/vid/avc1/1280x720/…`.
  (int, int)? _dimensions(String url) {
    final match = RegExp(r'/(\d{2,4})x(\d{2,4})/').firstMatch(url);
    if (match == null) return null;
    return (int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  String _title(String? text, String? author) {
    final trimmed = Strings.sanitize(text ?? '')
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (trimmed.isEmpty) {
      return author == null ? 'X post' : '${Strings.safeTitle(author)} on X';
    }
    return Strings.truncate(trimmed, 70, ellipsis: '…');
  }

  /// The endpoint wants a token derived from the post id. It is a cache key
  /// rather than a secret — the same derivation the embed script uses.
  static String _token(String id) {
    final numeric = double.tryParse(id);
    if (numeric == null) return '0';
    return _base36(
      (numeric / 1e15) * math.pi,
    ).replaceAll(RegExp(r'(0+|\.)'), '');
  }

  /// Base-36 of a fractional double, matching JavaScript's Number.toString(36).
  static String _base36(double value) {
    final whole = value.truncate();
    final buffer = StringBuffer(whole.toRadixString(36));
    var fraction = value - whole;
    if (fraction <= 0) return buffer.toString();

    buffer.write('.');
    for (var i = 0; i < 20 && fraction > 0; i++) {
      fraction *= 36;
      final digit = fraction.floor();
      buffer.write(digit.toRadixString(36));
      fraction -= digit;
    }
    return buffer.toString();
  }
}
