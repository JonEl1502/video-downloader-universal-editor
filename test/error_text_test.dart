import 'package:all_video_downloader/core/utils/error_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ErrorText.humanize', () {
    test('collapses a yt-dlp TikTok dump to one sentence', () {
      const raw = '''
WARNING: [TikTok] The extractor is attempting impersonation, but no
impersonate target is available. If you encounter errors, then see
https://github.com/yt-dlp/yt-dlp#impersonation for information on installing
the required dependencies
ERROR: [TikTok] 7674952212899958038: Unable to extract universal data for
rehydration; please report this issue on
https://github.com/yt-dlp/yt-dlp/issues?q= , filling out the appropriate issue
template. Confirm you are on the latest version using  yt-dlp -U''';

      expect(
        ErrorText.humanize(raw),
        'That platform changed its page — update extractors and retry.',
      );
    });

    test('reads the ERROR line, not the WARNING above it', () {
      const raw = 'WARNING: something noisy\nERROR: Video unavailable';
      expect(ErrorText.humanize(raw), 'That video is no longer available.');
    });

    test('names the ExoPlayer failure in plain words', () {
      const raw = 'PlatformException(VideoError, Video player had error '
          'androidx.media3.exoplayer.ExoPlaybackException: Source error, '
          'null, null)';
      expect(ErrorText.humanize(raw), 'This file will not play on this device.');
    });

    test('leaves an already-human message alone', () {
      expect(ErrorText.humanize('Download cancelled.'), 'Download cancelled.');
    });

    test('trims an unrecognised message to a glance', () {
      final raw = 'Something odd happened ${'and kept happening ' * 12}';
      final result = ErrorText.humanize(raw);
      expect(result.length, lessThanOrEqualTo(ErrorText.maxLength + 1));
      expect(result, endsWith('…'));
    });

    test('falls back when the raw text is all scaffolding', () {
      expect(
        ErrorText.humanize('WARNING: noise\n  at frame\n', fallback: 'Nope.'),
        'Nope.',
      );
    });

    test('humanizeOrNull keeps null null', () {
      expect(ErrorText.humanizeOrNull(null), isNull);
      expect(ErrorText.humanizeOrNull('   '), isNull);
    });
  });
}
