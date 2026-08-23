import 'strings.dart';

/// What kind of thing a URL points at, once we have looked at it.
enum MediaKind { video, photo, audio, unknown }

/// URL hygiene: what counts as a link, which platform it belongs to, and what
/// we can tell about it before making a single request.
class UrlUtils {
  UrlUtils._();

  /// Finds the first http(s) URL inside arbitrary text — clipboard contents are
  /// usually a link with a share blurb wrapped around it.
  static String? extract(String text) {
    final match = RegExp(
      r'https?://[^\s<>"]+',
      caseSensitive: false,
    ).firstMatch(text);
    if (match != null) return match.group(0);

    // Bare hosts get a scheme so `instagram.com/reel/x` still resolves.
    final bare = RegExp(
      r'^\s*((?:[\w-]+\.)+[a-z]{2,}(?:/[^\s]*)?)\s*$',
      caseSensitive: false,
    ).firstMatch(text);
    return bare == null ? null : 'https://${bare.group(1)}';
  }

  static Uri? parse(String input) {
    final normalized = extract(input.trim());
    if (normalized == null) return null;
    final uri = Uri.tryParse(normalized);
    if (uri == null || !uri.hasAuthority) return null;
    return uri;
  }

  static bool isValid(String input) => parse(input) != null;

  /// instagram.com — `www.` and other leading subdomains dropped so it matches
  /// a source's host list.
  static String host(Uri uri) {
    final host = uri.host.toLowerCase();
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  static const Map<String, MediaKind> _extensionKinds = {
    '.mp4': MediaKind.video,
    '.m4v': MediaKind.video,
    '.mov': MediaKind.video,
    '.webm': MediaKind.video,
    '.mkv': MediaKind.video,
    '.avi': MediaKind.video,
    '.m3u8': MediaKind.video,
    '.jpg': MediaKind.photo,
    '.jpeg': MediaKind.photo,
    '.png': MediaKind.photo,
    '.gif': MediaKind.photo,
    '.webp': MediaKind.photo,
    '.heic': MediaKind.photo,
    '.mp3': MediaKind.audio,
    '.m4a': MediaKind.audio,
    '.aac': MediaKind.audio,
    '.wav': MediaKind.audio,
    '.opus': MediaKind.audio,
    '.flac': MediaKind.audio,
  };

  /// Best guess from the path alone, before any network call.
  static MediaKind kindFromPath(String path) {
    final lower = path.toLowerCase();
    for (final entry in _extensionKinds.entries) {
      if (lower.endsWith(entry.key)) return entry.value;
    }
    return MediaKind.unknown;
  }

  /// Authoritative once we have a response header.
  static MediaKind kindFromMimeType(String? mimeType) {
    if (mimeType == null) return MediaKind.unknown;
    final type = mimeType.split(';').first.trim().toLowerCase();
    if (type.startsWith('video/')) return MediaKind.video;
    if (type.startsWith('image/')) return MediaKind.photo;
    if (type.startsWith('audio/')) return MediaKind.audio;
    // HLS manifests are served as text but are video.
    if (type.contains('mpegurl')) return MediaKind.video;
    return MediaKind.unknown;
  }

  static String extensionFor(MediaKind kind, String? mimeType, String path) {
    final fromPath = RegExp(
      r'\.[a-z0-9]{2,5}$',
      caseSensitive: false,
    ).firstMatch(path.toLowerCase())?.group(0);
    if (fromPath != null && _extensionKinds.containsKey(fromPath)) {
      return fromPath;
    }
    final type = mimeType?.split('/').last.split(';').first.trim();
    if (type != null && type.isNotEmpty && type.length <= 5) return '.$type';
    return switch (kind) {
      MediaKind.video => '.mp4',
      MediaKind.photo => '.jpg',
      MediaKind.audio => '.m4a',
      MediaKind.unknown => '.bin',
    };
  }

  /// A filename that survives every filesystem we might land on.
  static String sanitizeFileName(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[^\w\s.-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'siphon';
    return Strings.truncate(cleaned, 60).trim();
  }

  /// Last path segment, used as a fallback title.
  static String titleFromUrl(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return host(uri);
    final last = Uri.decodeComponent(segments.last);
    return Strings.safeTitle(
      last.replaceAll(RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false), ''),
    );
  }
}
