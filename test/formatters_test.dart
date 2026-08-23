import 'package:all_video_downloader/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bytes reads the way a transfer does', () {
    expect(Formatters.bytes(0), '0 B');
    expect(Formatters.bytes(900), '900 B');
    expect(Formatters.bytes(1024 * 1024 * 48 + 600000), '48.6 MB');
  });

  test('duration collapses the hour when there is none', () {
    expect(Formatters.duration(const Duration(seconds: 41)), '0:41');
    expect(Formatters.duration(const Duration(minutes: 2, seconds: 4)), '2:04');
    expect(
      Formatters.duration(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });

  test('timecode is fixed width for the editor', () {
    expect(Formatters.timecode(const Duration(seconds: 7)), '00:07');
    expect(Formatters.timecode(const Duration(minutes: 12)), '12:00');
  });

  test('eta says nothing rather than guessing at zero rate', () {
    expect(Formatters.eta(1000, 0), '—');
    expect(Formatters.eta(1000, 100), '10s left');
  });
}
