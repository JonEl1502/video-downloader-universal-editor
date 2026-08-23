import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/media_rendition.dart';
import '../services/http_service.dart';
import '../utils/strings.dart';
import '../utils/url_utils.dart';

/// What a page's own metadata says it contains.
class PageMedia {
  const PageMedia({
    required this.renditions,
    this.title,
    this.posterUrl,
    this.durationSeconds,
  });

  final List<MediaRendition> renditions;
  final String? title;
  final String? posterUrl;
  final int? durationSeconds;

  bool get isEmpty => renditions.isEmpty;
}

/// Reads a page's declared media out of its own HTML.
///
/// This is the standards-based half of extraction: Open Graph, Twitter cards,
/// oEmbed and JSON-LD are the metadata sites publish so link previews work,
/// and a great many of them name the media file outright. No private endpoints
/// and no scraping of rendered markup — if a site does not advertise its media,
/// this finds nothing and says so.
class HtmlExtractor {
  static final HtmlExtractor _instance = HtmlExtractor._internal();
  factory HtmlExtractor() => _instance;
  HtmlExtractor._internal();

  final HttpService _http = HttpService();

  /// Pages can be large; the metadata we want lives in the head.
  static const int _maxBytes = 512 * 1024;

  Future<PageMedia> extract(Uri uri) async {
    final html = await _fetchHtml(uri);
    if (html == null) return const PageMedia(renditions: []);

    final title =
        _metaContent(html, ['og:title', 'twitter:title']) ??
        _tagText(html, 'title');

    final poster = _absolute(
      uri,
      _metaContent(html, ['og:image:secure_url', 'og:image', 'twitter:image']),
    );

    final duration = int.tryParse(
      _metaContent(html, ['og:video:duration', 'video:duration']) ?? '',
    );

    final found = <String, MediaRendition>{};

    void add(String? url, MediaKind kind, String label, {String? mimeType}) {
      final absolute = _absolute(uri, url);
      if (absolute == null || found.containsKey(absolute)) return;
      found[absolute] = MediaRendition(
        label: label,
        url: absolute,
        kind: kind,
        mimeType: mimeType,
      );
    }

    // Open Graph / Twitter card video.
    for (final key in const [
      'og:video:secure_url',
      'og:video:url',
      'og:video',
      'twitter:player:stream',
    ]) {
      add(_metaContent(html, [key]), MediaKind.video, 'Video');
    }

    // Inline <video src> and its <source> children.
    for (final match in RegExp(
      r'''<(?:video|source)\b[^>]*\bsrc\s*=\s*["']([^"']+)["'][^>]*>''',
      caseSensitive: false,
    ).allMatches(html)) {
      final url = _decode(match.group(1));
      add(url, UrlUtils.kindFromPath(url ?? ''), 'Video');
    }

    // JSON-LD contentUrl, which VideoObject markup uses.
    for (final match in RegExp(
      r'"contentUrl"\s*:\s*"([^"]+)"',
      caseSensitive: false,
    ).allMatches(html)) {
      final url = _decode(match.group(1))?.replaceAll(r'\/', '/');
      final kind = UrlUtils.kindFromPath(url ?? '');
      if (kind != MediaKind.unknown) add(url, kind, 'Video');
    }

    // oEmbed, which sometimes carries a media URL the page itself does not.
    if (found.isEmpty) {
      final oembed = await _viaOembed(uri, html);
      if (oembed != null) add(oembed, MediaKind.video, 'Video');
    }

    // Nothing but a poster? A photo post is still worth saving.
    if (found.isEmpty && poster != null) {
      add(poster, MediaKind.photo, 'Image');
    }

    return PageMedia(
      renditions: found.values.toList(),
      title: title == null ? null : Strings.safeTitle(title),
      posterUrl: poster,
      durationSeconds: duration,
    );
  }

  Future<String?> _fetchHtml(Uri uri) async {
    try {
      final response = await _http.client.get<String>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.plain,
          headers: {'Accept': 'text/html,application/xhtml+xml'},
        ),
      );
      final body = response.data;
      if (response.statusCode != 200 || body == null) return null;
      return body.length > _maxBytes ? body.substring(0, _maxBytes) : body;
    } on DioException {
      return null;
    }
  }

  /// Follow a `rel="alternate" type="application/json+oembed"` link.
  Future<String?> _viaOembed(Uri uri, String html) async {
    final link = RegExp(
      r'''<link\b[^>]*application/json\+oembed[^>]*>''',
      caseSensitive: false,
    ).firstMatch(html)?.group(0);
    if (link == null) return null;

    final href = _decode(
      RegExp(
        r'''href\s*=\s*["']([^"']+)["']''',
        caseSensitive: false,
      ).firstMatch(link)?.group(1),
    );
    final endpoint = _absolute(uri, href);
    if (endpoint == null) return null;

    try {
      final response = await _http.client.get<dynamic>(endpoint);
      final body = response.data is String
          ? jsonDecode(response.data as String)
          : response.data;
      if (body is! Map) return null;

      // Some providers give the file directly; others only give an iframe.
      final direct = body['url'] ?? body['video_url'];
      if (direct is String &&
          UrlUtils.kindFromPath(direct) != MediaKind.unknown) {
        return direct;
      }

      final iframe = body['html'];
      if (iframe is String) {
        final src = _decode(
          RegExp(
            r'''src\s*=\s*["']([^"']+)["']''',
            caseSensitive: false,
          ).firstMatch(iframe)?.group(1),
        );
        if (src != null && UrlUtils.kindFromPath(src) != MediaKind.unknown) {
          return src;
        }
      }
    } on DioException {
      return null;
    } on FormatException {
      return null;
    }
    return null;
  }

  /// First matching `<meta>` content for any of [keys], by property or name.
  String? _metaContent(String html, List<String> keys) {
    for (final key in keys) {
      final escaped = RegExp.escape(key);
      for (final pattern in [
        '''<meta\\b[^>]*(?:property|name)\\s*=\\s*["']$escaped["'][^>]*'''
            '''content\\s*=\\s*["']([^"']*)["']''',
        '''<meta\\b[^>]*content\\s*=\\s*["']([^"']*)["'][^>]*'''
            '''(?:property|name)\\s*=\\s*["']$escaped["']''',
      ]) {
        final match = RegExp(pattern, caseSensitive: false).firstMatch(html);
        final value = _decode(match?.group(1));
        if (value != null && value.isNotEmpty) return value;
      }
    }
    return null;
  }

  String? _tagText(String html, String tag) => _decode(
    RegExp(
      '<$tag[^>]*>(.*?)</$tag>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html)?.group(1),
  );

  String? _absolute(Uri base, String? url) {
    if (url == null || url.isEmpty) return null;
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;
    return parsed.hasScheme
        ? parsed.toString()
        : base.resolveUri(parsed).toString();
  }

  /// The handful of entities that actually show up in meta content.
  static String? _decode(String? value) => value
      ?.replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
}
