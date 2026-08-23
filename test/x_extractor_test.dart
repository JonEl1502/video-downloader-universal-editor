import 'package:all_video_downloader/core/extractors/x_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('claims post links on both hosts', () {
    expect(
      XExtractor.handles(Uri.parse('https://x.com/ElofsonJess/status/1234567890')),
      isTrue,
    );
    expect(
      XExtractor.handles(
        Uri.parse('https://twitter.com/nasa/status/18/video/1'),
      ),
      isTrue,
    );
  });

  test('leaves alone anything that is not a post', () {
    expect(XExtractor.handles(Uri.parse('https://x.com/nasa')), isFalse);
    expect(XExtractor.handles(Uri.parse('https://x.com/nasa/status/abc')),
        isFalse);
    expect(
      XExtractor.handles(Uri.parse('https://youtube.com/watch?v=1')),
      isFalse,
    );
  });
}
