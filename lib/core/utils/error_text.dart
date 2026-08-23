/// Turning engine noise into one sentence a person can act on.
///
/// yt-dlp, ffmpeg and Dio all report failures in their own register — stack
/// frames, GitHub issue links, "please report this", a warning paragraph that
/// is not even the error. None of that belongs on a queue card, so everything
/// on its way to the UI goes through here first: known failures get a short
/// human line, anything unrecognised gets trimmed down to its first clause.
class ErrorText {
  ErrorText._();

  /// The longest a message may be before it stops being a glance and starts
  /// being a paragraph.
  static const int maxLength = 96;

  static const String _generic = 'That did not work — try again.';

  /// Patterns matched against the lower-cased raw text, first hit wins, so the
  /// specific ones come before the general.
  static const List<(String, String)> _rules = [
    // Extractor drift — the site changed and yt-dlp has to catch up.
    (
      'universal data for rehydration',
      'That platform changed its page — '
          'update extractors and retry.',
    ),
    (
      'unable to extract',
      'That platform changed its page — '
          'update extractors and retry.',
    ),
    (
      'unable to parse',
      'That platform changed its page — '
          'update extractors and retry.',
    ),
    ('no video formats found', 'No downloadable video on that page.'),
    ('unsupported url', "That link isn't supported."),
    ('impersonat', 'That platform is blocking this device.'),

    // Access.
    ('sign in to confirm', 'That one needs a sign-in.'),
    ('confirm your age', 'That one is age-restricted.'),
    ('age-restricted', 'That one is age-restricted.'),
    ('members-only', 'That one is for channel members only.'),
    ('private video', 'That video is private.'),
    ('is private', 'That post is private.'),
    ('video unavailable', 'That video is no longer available.'),
    ('has been removed', 'That video has been removed.'),
    ('account has been terminated', 'That account is gone.'),
    ('not available in your country', 'That video is blocked in your region.'),
    ('geo restrict', 'That video is blocked in your region.'),
    ('geo-restrict', 'That video is blocked in your region.'),
    ('login required', 'That one needs a sign-in.'),
    ('cookies', 'That one needs a sign-in.'),

    // Shape of the thing.
    ('is live', 'Live streams cannot be downloaded.'),
    ('premieres in', 'That video has not premiered yet.'),
    (
      'requested format is not available',
      'That quality is not offered — '
          'pick another.',
    ),

    // Transport.
    ('http error 429', 'Too many requests — wait a minute and retry.'),
    ('too many requests', 'Too many requests — wait a minute and retry.'),
    ('http error 403', 'That platform refused the download.'),
    ('http error 404', 'That link no longer exists.'),
    ('http error 5', 'That platform is having trouble — try again.'),
    ('unable to download webpage', 'Could not reach that page.'),
    ('name or service not known', 'No connection — check your network.'),
    ('failed host lookup', 'No connection — check your network.'),
    ('network is unreachable', 'No connection — check your network.'),
    ('connection reset', 'The connection dropped — retry.'),
    ('connection closed', 'The connection dropped — retry.'),
    ('timed out', 'That took too long to answer.'),
    ('timeout', 'That took too long to answer.'),
    ('certificate', 'That site has an untrusted certificate.'),

    // Playback and rendering — a file that landed but will not open.
    ('exoplaybackexception', 'This file will not play on this device.'),
    ('source error', 'This file will not play on this device.'),
    ('videoerror', 'This file will not play on this device.'),
    ('unable to determine', 'This file will not play on this device.'),
    ('no such file', 'That file is no longer on this device.'),

    // Local.
    ('no space left', 'Out of storage on this device.'),
    ('permission denied', 'No permission to write that file.'),
    ('ffmpeg', 'Merging the audio and video failed.'),
  ];

  /// Lines that are scaffolding rather than the failure.
  static final RegExp _noise = RegExp(
    r'^(warning|debug|\[debug\]|please report|confirm you are|if you encounter'
    r'|filling out|traceback|\s*file "|\s*at )',
    caseSensitive: false,
  );

  /// `ERROR: [TikTok] 7674952212899958038: ` and friends.
  static final RegExp _prefixes = RegExp(
    r'^(error|warning)\s*:\s*|^\[[^\]]+\]\s*|^[\w.-]+\s*:\s*(?=\D)',
    caseSensitive: false,
  );

  static final RegExp _urls = RegExp(r'https?://\S+');
  static final RegExp _ansi = RegExp(r'\x1B\[[0-9;]*m');
  static final RegExp _whitespace = RegExp(r'\s+');

  /// The one line to show a user for [raw].
  ///
  /// [fallback] is what they see when the raw text carries no signal at all —
  /// pass something specific to the operation when there is one.
  static String humanize(Object? raw, {String fallback = _generic}) {
    final text = _clean(raw);
    if (text.isEmpty) return fallback;

    final haystack = text.toLowerCase();
    for (final (needle, message) in _rules) {
      if (haystack.contains(needle)) return message;
    }
    return _shorten(text);
  }

  /// Same, but null in, null out — for the places that show an error card only
  /// when there is an error.
  static String? humanizeOrNull(Object? raw) {
    final text = _clean(raw);
    if (text.isEmpty) return null;
    return humanize(text);
  }

  /// Strip the scaffolding and keep the sentence that names the failure.
  static String _clean(Object? raw) {
    if (raw == null) return '';
    var text = raw is String ? raw : '$raw';
    text = text.replaceAll(_ansi, '');

    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !_noise.hasMatch(l))
        .toList();
    if (lines.isEmpty) return '';

    // The ERROR line is the one that matters; without one, the first line that
    // survived the noise filter is the best guess.
    final line = lines.firstWhere(
      (l) => l.toLowerCase().startsWith('error'),
      orElse: () => lines.first,
    );

    return line
        .replaceFirst(_prefixes, '')
        .replaceFirst(_prefixes, '') // 'ERROR: [TikTok] 123: ' takes two passes
        .replaceAll(_urls, '')
        .replaceAll(_whitespace, ' ')
        .trim();
  }

  /// Cut an unrecognised message at a sentence boundary where there is one,
  /// so it reads as a statement rather than a truncated log line.
  static String _shorten(String text) {
    var value = text;

    final stop = value.indexOf(RegExp(r'[.;] '));
    if (stop > 0 && stop < maxLength) value = value.substring(0, stop);

    value = value.replaceAll(RegExp(r'[\s,;:]+$'), '');
    if (value.length > maxLength) {
      final cut = value.lastIndexOf(' ', maxLength);
      value = '${value.substring(0, cut > 40 ? cut : maxLength).trimRight()}…';
      return value;
    }

    if (value.isEmpty) return _generic;
    final head = value[0].toUpperCase() + value.substring(1);
    return RegExp(r'[.!?…]$').hasMatch(head) ? head : '$head.';
  }
}
