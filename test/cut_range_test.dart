import 'package:all_video_downloader/core/services/encoder_service.dart';
import 'package:all_video_downloader/data/models/cut_range.dart';
import 'package:all_video_downloader/data/models/edit_project.dart';
import 'package:flutter_test/flutter_test.dart';

CutRange cut(int from, int to) =>
    CutRange(start: Duration(seconds: from), end: Duration(seconds: to));

/// Segments as plain second pairs, so failures read at a glance.
List<(int, int)> plain(List<Segment> segments) =>
    segments.map((s) => (s.start.inSeconds, s.end.inSeconds)).toList();

void main() {
  const whole = Duration.zero;
  const end = Duration(seconds: 60);

  group('segments', () {
    test('no cuts leaves one unbroken stretch', () {
      expect(plain(segmentsFor(const [], whole, end)), [(0, 60)]);
    });

    test('an interior cut splits it in two', () {
      expect(
        plain(segmentsFor([cut(20, 30)], whole, end)),
        [(0, 20), (30, 60)],
      );
    });

    test('cuts apply in time order, not the order they were made', () {
      expect(
        plain(segmentsFor([cut(40, 50), cut(10, 15)], whole, end)),
        [(0, 10), (15, 40), (50, 60)],
      );
    });

    test('overlapping cuts become one', () {
      expect(
        plain(segmentsFor([cut(10, 30), cut(20, 40)], whole, end)),
        [(0, 10), (40, 60)],
      );
    });

    test('touching cuts become one, leaving no zero-length sliver', () {
      expect(
        plain(segmentsFor([cut(10, 20), cut(20, 30)], whole, end)),
        [(0, 10), (30, 60)],
      );
    });

    test('a cut reaching an edge does not leave an empty stretch', () {
      expect(plain(segmentsFor([cut(0, 20)], whole, end)), [(20, 60)]);
      expect(plain(segmentsFor([cut(40, 60)], whole, end)), [(0, 40)]);
    });

    test('cutting everything leaves nothing', () {
      expect(segmentsFor([cut(0, 60)], whole, end), isEmpty);
    });

    test('cuts outside the trim are clamped into it', () {
      // Trimmed to 10–50; a cut from 0–20 can only remove 10–20.
      expect(
        plain(
          segmentsFor(
            [cut(0, 20)],
            const Duration(seconds: 10),
            const Duration(seconds: 50),
          ),
        ),
        [(20, 50)],
      );
    });
  });

  group('project', () {
    const project = EditProject(
      sourcePath: '/tmp/clip.mp4',
      duration: Duration(seconds: 60),
    );

    test('kept duration is the trim minus the cuts', () {
      final withCuts = project.copyWith(cuts: [cut(10, 20), cut(40, 45)]);
      expect(withCuts.keptDuration, const Duration(seconds: 45));
    });

    test('a cut alone makes the project worth rendering', () {
      expect(project.isUntouched, isTrue);
      expect(project.copyWith(cuts: [cut(10, 20)]).isUntouched, isFalse);
    });
  });

  group('graph', () {
    final encoder = EncoderService();
    const project = EditProject(
      sourcePath: '/tmp/clip.mp4',
      duration: Duration(seconds: 60),
    );

    String graphOf(List<String> args) {
      final i = args.indexOf('-filter_complex');
      return i < 0 ? '' : args[i + 1];
    }

    test('cuts are rendered as trimmed pieces joined back together', () {
      final args = encoder.compositeArgs(
        project.copyWith(cuts: [cut(20, 30)], layers: []),
        '/tmp/out.mp4',
        null,
      );
      final graph = graphOf(args);

      expect(graph, contains('trim=start=0.000:end=20.000'));
      expect(graph, contains('trim=start=30.000:end=60.000'));
      expect(graph, contains('atrim=start=30.000:end=60.000'));
      expect(graph, contains('concat=n=2:v=1:a=1'));
    });

    test('the decoder seek is dropped once the graph owns the timing', () {
      // -ss before the input would shift the clock the trim filter reads
      // from, and every cut time would land somewhere else.
      final args = encoder.compositeArgs(
        project.copyWith(cuts: [cut(20, 30)]),
        '/tmp/out.mp4',
        null,
      );
      expect(args, isNot(contains('-ss')));
    });

    test('without cuts the decoder is seeked, which is far cheaper', () {
      final args = encoder.compositeArgs(
        project.copyWith(trimStart: const Duration(seconds: 5)),
        '/tmp/out.mp4',
        null,
      );
      expect(args, contains('-ss'));
      expect(graphOf(args), isNot(contains('concat=n=')));
    });
  });
}
