import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../data/models/detected_media.dart';
import '../../data/models/media_rendition.dart';
import '../config/app_config.dart';
import '../extractors/html_extractor.dart';
import '../extractors/x_extractor.dart';
import '../extractors/youtube_extractor.dart';
import '../extractors/ytdlp_extractor.dart';
import '../utils/url_utils.dart';
import 'http_service.dart';
import 'media_service.dart';

/// Why a link could not be turned into something downloadable.
class ResolverException implements Exception {
  const ResolverException(this.message, {this.isExtractorGap = false});

  final String message;

  /// True when the link is a real page we simply cannot extract from here —
  /// worth telling the user about differently from a dead link.
  final bool isExtractorGap;

  @override
  String toString() => message;
}

/// Turns a pasted link into [DetectedMedia].
///
/// Four paths, cheapest first:
///  1. A direct media URL — one probe tells us the type and size, and that is
///     a complete answer.
///  2. A public post on X, through the syndication endpoint that renders
///     embedded tweets.
///  3. YouTube, in pure Dart — a few requests, no runtime to unpack.
///  4. Any page that advertises its media in its own metadata — Open Graph,
///     Twitter cards, oEmbed, JSON-LD. A lot of the web does.
///  5. yt-dlp, which covers the long tail and is the only path that can mux
///     the separate video and audio streams big sites now serve. It costs a
///     runtime start, so it goes last.
///  6. [AppConfig.resolverEndpoint], if one is configured.
///
/// Login-walled, private and DRM-protected media is out of reach of all four,
/// and the user is told so rather than left with a spinner.
class ResolverService {
  static final ResolverService _instance = ResolverService._internal();
  factory ResolverService() => _instance;
  ResolverService._internal();

  final HttpService _http = HttpService();
  final MediaService _media = MediaService();
  final XExtractor _x = XExtractor();
  final YoutubeExtractor _youtube = YoutubeExtractor();
  final HtmlExtractor _html = HtmlExtractor();
  final YtDlpExtractor _ytdlp = YtDlpExtractor();

  Future<DetectedMedia> resolve(String input) async {
    final uri = UrlUtils.parse(input);
    if (uri == null) {
      throw const ResolverException('That does not look like a link.');
    }

    final source = _media.forUrl(uri.toString());
    final tag = source.name.toUpperCase();
    final looksDirect = UrlUtils.kindFromPath(uri.path) != MediaKind.unknown;

    // 1. A direct file is the cheapest answer and needs nothing else.
    if (looksDirect) {
      final direct = await _tryDirect(uri, tag);
      if (direct != null) return direct;
    }

    // 2. X's public embed API.
    if (XExtractor.handles(uri)) {
      final page = await _attempt(() => _x.extract(uri));
      if (page != null) return _fromPage(uri, tag, source.thumb, page);
    }

    // 3. YouTube without leaving Dart. Tops out at 720p, which is why yt-dlp
    // still gets a turn below.
    if (YoutubeExtractor.handles(uri)) {
      final page = await _attempt(() => _youtube.extract(uri));
      if (page != null) return _fromPage(uri, tag, source.thumb, page);
    }

    // 4. Whatever the page says about itself.
    final page = await _attempt(() => _html.extract(uri));
    if (page != null) return _fromPage(uri, tag, source.thumb, page);

    // 5. The deep extractor. Its reason for failing is worth keeping: it is
    // the last thing that tried, so its complaint is the useful one.
    final ytdlpReady = await _ytdlp.isAvailable;
    String? deepReason = ytdlpReady ? null : 'yt-dlp is not running.';
    if (ytdlpReady) {
      final deep = await _attempt(() => _ytdlp.extract(uri));
      if (deep != null) return _fromPage(uri, tag, source.thumb, deep);
      deepReason = _ytdlp.lastError;
    }

    // 6. A configured extractor service, for everything else.
    if (AppConfig.hasResolver) {
      return _viaResolver(uri, tag);
    }

    if (!looksDirect) {
      final direct = await _tryDirect(uri, tag);
      if (direct != null) return direct;
    }

    if (deepReason != null && deepReason.isNotEmpty) {
      throw ResolverException(
        '$deepReason Try Update on the Extractors card.',
        isExtractorGap: true,
      );
    }

    throw ResolverException(
      'No media on that ${source.name} link — public posts usually work.',
      isExtractorGap: true,
    );
  }

  /// Run one extractor. Returns null when it found nothing *or* when it threw.
  ///
  /// Extractors talk to third-party endpoints through third-party packages, so
  /// any of them can fail in ways their signatures do not admit — including
  /// [Error]s, which `on Exception` would let through. A broken link in the
  /// chain must cost us that link and nothing more.
  Future<PageMedia?> _attempt(Future<PageMedia> Function() extractor) async {
    try {
      final page = await extractor();
      return page.isEmpty ? null : page;
    } catch (_) {
      return null;
    }
  }

  /// Turn an extractor's findings into a detected item, filling in the size of
  /// the best rendition so the card can state it.
  Future<DetectedMedia> _fromPage(
    Uri uri,
    String tag,
    List<Color> thumb,
    PageMedia page,
  ) async {
    final renditions = await _withSizes(page.renditions);
    return DetectedMedia(
      pageUrl: uri.toString(),
      source: tag,
      title: (page.title?.isNotEmpty ?? false)
          ? page.title!
          : UrlUtils.titleFromUrl(uri),
      renditions: renditions,
      thumb: thumb,
      durationSeconds: page.durationSeconds,
      posterUrl: page.posterUrl,
    );
  }

  /// Ask the CDN how big the best rendition is. One request, so the detected
  /// card can show a real weight instead of "size unknown".
  Future<List<MediaRendition>> _withSizes(
    List<MediaRendition> renditions,
  ) async {
    if (renditions.isEmpty || renditions.first.isKnownSize) return renditions;
    // Nothing to probe when the URL is only decided at download time.
    if (renditions.first.url.isEmpty) return renditions;
    try {
      final response = await _http.probe(renditions.first.url);
      final size = HttpService.contentLength(response.headers);
      if (size == null) return renditions;
      return [
        MediaRendition(
          label: renditions.first.label,
          url: renditions.first.url,
          kind: renditions.first.kind,
          mimeType: renditions.first.mimeType,
          sizeBytes: size,
          width: renditions.first.width,
          height: renditions.first.height,
          headers: renditions.first.headers,
        ),
        ...renditions.skip(1),
      ];
    } on DioException {
      return renditions;
    }
  }

  /// Probe [uri]; returns null when it is not media we can take directly.
  Future<DetectedMedia?> _tryDirect(Uri uri, String sourceTag) async {
    final Response<dynamic> response;
    try {
      response = await _http.probe(uri.toString());
    } on DioException catch (e) {
      throw ResolverException(_describe(e));
    }

    final status = response.statusCode ?? 0;
    if (status >= 400) {
      if (status == 403 || status == 401) {
        throw const ResolverException(
          'That link is behind a login or a hotlink block.',
        );
      }
      return null;
    }

    final mimeType = response.headers.value('content-type');
    var kind = UrlUtils.kindFromMimeType(mimeType);
    if (kind == MediaKind.unknown) kind = UrlUtils.kindFromPath(uri.path);
    if (kind == MediaKind.unknown) return null;

    final size = HttpService.contentLength(response.headers);
    final source = _media.forUrl(uri.toString());

    return DetectedMedia(
      pageUrl: uri.toString(),
      source: sourceTag,
      title: UrlUtils.titleFromUrl(uri),
      thumb: source.thumb,
      renditions: [
        MediaRendition(
          label: 'Original',
          url: uri.toString(),
          kind: kind,
          mimeType: mimeType,
          sizeBytes: size,
        ),
      ],
    );
  }

  /// Hand the page URL to the configured extractor.
  Future<DetectedMedia> _viaResolver(Uri uri, String sourceTag) async {
    final Response<dynamic> response;
    try {
      response = await _http.client.post<dynamic>(
        AppConfig.resolverEndpoint,
        data: {'url': uri.toString()},
        options: Options(
          headers: {
            if (AppConfig.resolverToken.isNotEmpty)
              'Authorization': 'Bearer ${AppConfig.resolverToken}',
          },
          sendTimeout: AppConfig.connectTimeout,
        ),
      );
    } on DioException catch (e) {
      throw ResolverException(_describe(e));
    }

    final body = response.data;
    if (response.statusCode != 200 || body is! Map) {
      throw ResolverException(
        'The resolver could not read that link '
        '(${response.statusCode ?? 'no response'}).',
      );
    }

    final renditions =
        ((body['renditions'] ?? body['formats']) as List?)
            ?.whereType<Map>()
            .map((r) => MediaRendition.fromJson(Map<String, dynamic>.from(r)))
            .where((r) => r.url.isNotEmpty)
            .toList() ??
        const <MediaRendition>[];

    if (renditions.isEmpty) {
      throw const ResolverException('Nothing downloadable at that link.');
    }

    final source = _media.forUrl(uri.toString());
    return DetectedMedia(
      pageUrl: uri.toString(),
      source: sourceTag,
      title: (body['title'] as String?)?.trim().isNotEmpty == true
          ? (body['title'] as String).trim()
          : UrlUtils.titleFromUrl(uri),
      renditions: renditions,
      thumb: source.thumb,
      durationSeconds: (body['durationSeconds'] as num?)?.toInt(),
      posterUrl: body['posterUrl'] as String?,
    );
  }

  static String _describe(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => 'That took too long to answer.',
    DioExceptionType.connectionError => 'No connection — check your network.',
    DioExceptionType.badCertificate =>
      'That site presented a certificate we could not verify.',
    _ => 'Could not reach that link.',
  };
}
