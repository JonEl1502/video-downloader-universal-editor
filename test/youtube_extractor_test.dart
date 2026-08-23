import 'package:all_video_downloader/core/extractors/youtube_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('videoId', () {
    test('reads a Shorts link, tracking parameters and all', () {
      // The exact shape that used to throw ArgumentError and kill the resolve.
      expect(
        YoutubeExtractor.videoId(
          Uri.parse(
            'https://youtube.com/shorts/gXAl1D5kvQ4?si=vXPdgmCYl5OswS4H',
          ),
        ),
        'gXAl1D5kvQ4',
      );
    });

    test('reads every other shape YouTube hands out', () {
      const id = 'gXAl1D5kvQ4';
      for (final url in [
        'https://www.youtube.com/watch?v=$id',
        'https://www.youtube.com/watch?v=$id&t=42s',
        'https://youtu.be/$id',
        'https://youtu.be/$id?si=abc123',
        'https://www.youtube.com/embed/$id',
        'https://www.youtube.com/live/$id',
        'https://www.youtube.com/v/$id',
      ]) {
        expect(YoutubeExtractor.videoId(Uri.parse(url)), id, reason: url);
      }
    });

    test('returns null rather than throwing on links with no video', () {
      for (final url in [
        'https://www.youtube.com/',
        'https://www.youtube.com/@somechannel',
        'https://www.youtube.com/shorts/',
        'https://www.youtube.com/watch?v=tooshort',
        'https://example.com/video.mp4',
      ]) {
        expect(YoutubeExtractor.videoId(Uri.parse(url)), isNull, reason: url);
      }
    });
  });

  group('handles', () {
    test('claims YouTube hosts only', () {
      expect(
        YoutubeExtractor.handles(Uri.parse('https://youtube.com/shorts/x')),
        isTrue,
      );
      expect(
        YoutubeExtractor.handles(Uri.parse('https://m.youtube.com/watch?v=x')),
        isTrue,
      );
      expect(YoutubeExtractor.handles(Uri.parse('https://youtu.be/x')), isTrue);
      expect(
        YoutubeExtractor.handles(Uri.parse('https://vimeo.com/12345')),
        isFalse,
      );
    });
  });
}
