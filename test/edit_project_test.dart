import 'package:all_video_downloader/data/models/edit_project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const source = '/tmp/clip.mp4';
  const full = Duration(seconds: 40);

  test('an untouched project needs no render', () {
    const project = EditProject(sourcePath: source, duration: full);
    expect(project.isUntouched, isTrue);
    expect(project.trimmedDuration, full);
  });

  test('trimming and speed change what the output runs to', () {
    const project = EditProject(
      sourcePath: source,
      duration: full,
      trimStart: Duration(seconds: 10),
      trimEnd: Duration(seconds: 30),
      speed: 2,
    );

    expect(project.isUntouched, isFalse);
    expect(project.trimmedDuration, const Duration(seconds: 20));
    expect(project.outputDuration, const Duration(seconds: 10));
  });

  test('canvas sizes follow the ratio', () {
    const base = EditProject(sourcePath: source, duration: full);
    expect(base.canvas, (1080, 1920));
    expect(base.copyWith(ratio: '1:1').canvas, (1080, 1080));
    expect(base.copyWith(ratio: '16:9').canvas, (1920, 1080));
  });

  test('a backwards selection cannot produce negative time', () {
    const project = EditProject(
      sourcePath: source,
      duration: full,
      trimStart: Duration(seconds: 30),
      trimEnd: Duration(seconds: 10),
    );
    expect(project.trimmedDuration, Duration.zero);
  });
}
