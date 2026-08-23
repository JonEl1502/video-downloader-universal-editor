import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('extract', () {
    test('pulls a link out of a share blurb', () {
      const text = 'Check this out https://x.com/nasa/status/18 amazing';
      expect(UrlUtils.extract(text), 'https://x.com/nasa/status/18');
    });

    test('adds a scheme to a bare host', () {
      expect(
        UrlUtils.extract('instagram.com/reel/Cx9j2Kd'),
        'https://instagram.com/reel/Cx9j2Kd',
      );
    });

    test('rejects text with no link in it', () {
      expect(UrlUtils.extract('just some words'), isNull);
    });
  });

  group('host', () {
    test('drops a www prefix so source matching works', () {
      expect(UrlUtils.host(Uri.parse('https://www.youtube.com/x')),
          'youtube.com');
    });
  });

  group('kind', () {
    test('reads the extension', () {
      expect(UrlUtils.kindFromPath('/a/b/clip.MP4'), MediaKind.video);
      expect(UrlUtils.kindFromPath('/a/b/pic.jpg'), MediaKind.photo);
      expect(UrlUtils.kindFromPath('/a/b/song.m4a'), MediaKind.audio);
      expect(UrlUtils.kindFromPath('/a/b/page'), MediaKind.unknown);
    });

    test('prefers the mime type, including HLS', () {
      expect(UrlUtils.kindFromMimeType('video/mp4; codecs=avc1'),
          MediaKind.video);
      expect(UrlUtils.kindFromMimeType('application/vnd.apple.mpegurl'),
          MediaKind.video);
      expect(UrlUtils.kindFromMimeType('text/html'), MediaKind.unknown);
    });
  });

  group('extensionFor', () {
    test('trusts a known extension on the path', () {
      expect(UrlUtils.extensionFor(MediaKind.video, null, '/clip.mov'), '.mov');
    });

    test('falls back to the mime type, then to the kind', () {
      expect(
        UrlUtils.extensionFor(MediaKind.video, 'video/webm', '/stream'),
        '.webm',
      );
      expect(UrlUtils.extensionFor(MediaKind.audio, null, '/stream'), '.m4a');
    });
  });

  test('sanitizeFileName keeps a usable name', () {
    expect(
      UrlUtils.sanitizeFileName('Voyager 1: heard / 15 billion miles!'),
      // Punctuation goes, and the gaps it leaves collapse to single spaces.
      'Voyager 1 heard 15 billion miles',
    );
    expect(UrlUtils.sanitizeFileName('///'), 'siphon');
  });
}
