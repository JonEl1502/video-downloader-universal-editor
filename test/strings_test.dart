import 'package:all_video_downloader/core/utils/strings.dart';
import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:all_video_downloader/data/models/download_task.dart';
import 'package:all_video_downloader/data/models/library_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A title with an emoji is the ordinary case, not an edge case — cutting one
  // in half leaves a lone surrogate that Flutter refuses to paint, which takes
  // down the whole list it was in.
  const emoji = 'Voyager 🚀 still phones home';

  group('truncate', () {
    test('never splits an emoji', () {
      // Index 9 lands inside the rocket's surrogate pair.
      final cut = Strings.truncate(emoji, 9);
      expect(cut, 'Voyager 🚀');
      expect(_isWellFormed(cut), isTrue);
    });

    test('counts what a reader sees, not code units', () {
      expect(Strings.truncate('🚀🚀🚀🚀', 2), '🚀🚀');
    });

    test('leaves short strings alone', () {
      expect(Strings.truncate('short', 40), 'short');
    });

    test('appends an ellipsis only when it actually cut', () {
      expect(Strings.truncate('short', 40, ellipsis: '…'), 'short');
      expect(Strings.truncate(emoji, 7, ellipsis: '…'), 'Voyager…');
    });
  });

  group('sanitize', () {
    test('drops an unpaired surrogate that arrived already broken', () {
      final broken = 'bad${String.fromCharCode(0xD83D)}end';
      expect(_isWellFormed(broken), isFalse);
      expect(Strings.sanitize(broken), 'badend');
    });

    test('keeps whole pairs intact', () {
      expect(Strings.sanitize(emoji), emoji);
    });
  });

  group('persisted records are cleaned on read', () {
    // Storage written before titles were sanitised is untrusted input on the
    // way back in — a lone surrogate restored from disk crashed the list that
    // rendered it.
    final brokenTitle = 'Voyager ${String.fromCharCode(0xD83D)} home';

    test('a download task cannot restore a broken title', () {
      final restored = DownloadTask.fromJson({
        'id': 'a',
        'url': 'https://cdn.example/clip.mp4',
        'title': brokenTitle,
        'source': 'LINK',
        'quality': 'Original',
        'kind': 'video',
        'savePath': '/tmp/x.mp4',
        'createdAt': DateTime(2026, 8, 19).toIso8601String(),
        'status': 'completed',
      });

      expect(_isWellFormed(brokenTitle), isFalse);
      expect(_isWellFormed(restored.title), isTrue);
    });

    test('a library item cannot restore a broken title', () {
      final restored = LibraryItem.fromJson({
        'path': '/tmp/x.mp4',
        'title': brokenTitle,
        'kind': 'video',
        'sizeBytes': 10,
        'savedAt': DateTime(2026, 8, 19).toIso8601String(),
      });

      expect(_isWellFormed(restored.title), isTrue);
    });
  });

  test('filenames stay well-formed after truncation', () {
    final long = '🚀' * 80;
    final name = UrlUtils.sanitizeFileName('A $long B');
    expect(_isWellFormed(name), isTrue);
  });
}

/// True when every surrogate is half of a proper pair — the exact condition
/// the text engine checks before it will build a paragraph.
bool _isWellFormed(String value) {
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      // A high surrogate must be followed by a low one.
      if (i + 1 >= units.length) return false;
      final next = units[i + 1];
      if (next < 0xDC00 || next > 0xDFFF) return false;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return false; // low surrogate with no high before it
    }
  }
  return true;
}
