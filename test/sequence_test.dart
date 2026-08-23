import 'package:all_video_downloader/core/services/encoder_service.dart';
import 'package:all_video_downloader/data/models/cut_range.dart';
import 'package:all_video_downloader/data/models/edit_project.dart';
import 'package:all_video_downloader/data/models/source_segment.dart';
import 'package:flutter_test/flutter_test.dart';

/// The filter graph as one string, which is how FFmpeg reads it.
String graphOf(List<String> args) {
  final i = args.indexOf('-filter_complex');
  return i < 0 ? '' : args[i + 1];
}

List<String> inputsOf(List<String> args) => [
      for (var i = 0; i < args.length - 1; i++)
        if (args[i] == '-i') args[i + 1],
    ];

void main() {
  final encoder = EncoderService();

  const base = EditProject(
    sourcePath: '/tmp/base.mp4',
    duration: Duration(seconds: 30),
  );

  group('tidySequence', () {
    test('leaves the two halves of a cut alone', () {
      // Cutting a clip in two produces exactly this shape. Fusing them back
      // would undo the edit — they are now separate objects on the track.
      final tidied = tidySequence(const [
        SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
        SourceSegment(start: Duration(seconds: 4), end: Duration(seconds: 9)),
      ]);

      expect(tidied, hasLength(2));
      expect(tidied.first.end, const Duration(seconds: 4));
      expect(tidied.last.start, const Duration(seconds: 4));
    });

    test('leaves a repeat alone — it is the same range twice, not one run', () {
      const piece =
          SourceSegment(start: Duration(seconds: 4), end: Duration(seconds: 6));
      expect(tidySequence(const [piece, piece]), hasLength(2));
    });

    test('does not fuse across files that merely abut in time', () {
      final tidied = tidySequence(const [
        SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
        SourceSegment(
          start: Duration(seconds: 4),
          end: Duration(seconds: 8),
          sourcePath: '/tmp/other.mp4',
        ),
      ]);
      expect(tidied, hasLength(2));
    });

    test('drops empty ranges', () {
      expect(
        tidySequence(const [
          SourceSegment(start: Duration(seconds: 2), end: Duration(seconds: 2)),
        ]),
        isEmpty,
      );
    });
  });

  group('stills in the running order', () {
    const still = SourceSegment(
      start: Duration.zero,
      end: Duration(seconds: 3),
      sourcePath: '/tmp/logo.jpg',
      isPhoto: true,
    );

    final project = base.copyWith(
      sequence: const [
        SourceSegment(start: Duration.zero, end: Duration(seconds: 5)),
        still,
      ],
    );

    test('a picture is looped and given an explicit length', () {
      final args = encoder.videoArgs(project, '/tmp/out.mp4', null);
      final at = args.indexOf('/tmp/logo.jpg');

      expect(at, greaterThan(0));
      expect(args.sublist(at - 8, at), contains('-loop'));
      expect(args.sublist(at - 8, at), contains('-t'));
    });

    test('a picture brings its own silence, so concat still gets pairs', () {
      final graph = graphOf(encoder.videoArgs(project, '/tmp/out.mp4', null));

      expect(graph, contains('anullsrc'));
      expect(graph, contains('concat=n=2:v=1:a=1'));
    });

    test('every block is squared up before it is concatenated', () {
      final graph = graphOf(encoder.videoArgs(project, '/tmp/out.mp4', null));

      // concat refuses streams that disagree, and material from two sources
      // never agrees on its own.
      expect('scale=1080:1920'.allMatches(graph).length, greaterThan(1));
      expect(graph, contains('fps=30'));
    });

    test('one still on its own still goes through the graph', () {
      // The direct seek path assumes a file with a timeline in it.
      final args = encoder.videoArgs(
        base.copyWith(sequence: const [still]),
        '/tmp/out.mp4',
        null,
      );

      expect(args.contains('-ss'), isFalse);
      expect(graphOf(args), contains('anullsrc'));
    });
  });

  group('per-clip level', () {
    test('a block carries its own gain into the mix', () {
      final graph = graphOf(
        encoder.videoArgs(
          base.copyWith(
            sequence: const [
              SourceSegment(
                start: Duration.zero,
                end: Duration(seconds: 5),
                volume: 0.4,
              ),
              SourceSegment(
                start: Duration(seconds: 5),
                end: Duration(seconds: 9),
                volume: 1.8,
              ),
            ],
          ),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, contains('volume=0.400'));
      expect(graph, contains('volume=1.800'));
    });

    test('a levelled clip is not a copy job, even on its own', () {
      // The direct seek path has nowhere to apply a level, so one clip with
      // one set has to go through the graph.
      const levelled = SourceSegment(
        start: Duration.zero,
        end: Duration(seconds: 30),
        volume: 0.5,
      );
      final project = base.copyWith(sequence: const [levelled]);

      expect(project.isUntouched, isFalse);
      expect(
        encoder.videoArgs(project, '/tmp/out.mp4', null).contains('-ss'),
        isFalse,
      );
    });

    test('an untouched block says nothing about level', () {
      final graph = graphOf(
        encoder.videoArgs(
          base.copyWith(
            sequence: const [
              SourceSegment(start: Duration.zero, end: Duration(seconds: 5)),
              SourceSegment(
                start: Duration(seconds: 5),
                end: Duration(seconds: 9),
              ),
            ],
          ),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, isNot(contains('volume=')));
    });
  });

  group('per-clip grade and framing', () {
    const plain = SourceSegment(
      start: Duration.zero,
      end: Duration(seconds: 5),
    );

    test('a block grades itself in its own chain', () {
      final graph = graphOf(
        encoder.videoArgs(
          base.copyWith(
            sequence: [
              plain,
              plain.withLook('Mono').copyWith(
                start: const Duration(seconds: 5),
                end: const Duration(seconds: 9),
              ),
            ],
          ),
          '/tmp/out.mp4',
          null,
        ),
      );

      // Exactly one block turns grey; the other is untouched.
      expect('hue=s=0'.allMatches(graph).length, 1);
    });

    test('the whole-piece grade stands aside once a block grades itself', () {
      // Otherwise the graded block is graded twice — its own, then the
      // piece's, on the way out.
      final project = base.copyWith(
        look: 'Punch',
        sequence: [plain, plain.withLook('Mono')],
      );
      final graph = graphOf(encoder.videoArgs(project, '/tmp/out.mp4', null));

      expect(project.hasClipLooks, isTrue);
      // Punch reaches the ungraded block and nothing else.
      expect('saturation=1.35'.allMatches(graph).length, 1);
      expect('hue=s=0'.allMatches(graph).length, 1);
    });

    test('an ungraded piece still grades once, on the way out', () {
      final graph = graphOf(
        encoder.videoArgs(
          base.copyWith(look: 'Punch', sequence: [plain, plain]),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect('saturation=1.35'.allMatches(graph).length, 1);
    });

    test('a letterboxed block is padded, not cropped', () {
      final graph = graphOf(
        encoder.videoArgs(
          base.copyWith(
            sequence: [plain, plain.copyWith(letterbox: true)],
          ),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, contains('force_original_aspect_ratio=decrease'));
      expect(graph, contains('pad=1080:1920'));
      // The block beside it still fills the canvas.
      expect(graph, contains('crop=1080:1920'));
    });

    test('a block with its own look is not a copy job', () {
      final project = base.copyWith(
        sequence: [
          const SourceSegment(
            start: Duration.zero,
            end: Duration(seconds: 30),
          ).withLook('Mono'),
        ],
      );

      expect(project.isUntouched, isFalse);
      expect(
        encoder.videoArgs(project, '/tmp/out.mp4', null).contains('-ss'),
        isFalse,
      );
    });
  });

  group('EditProject.resolvedSequence', () {
    test('derives from trim and cuts when there is no explicit order', () {
      final project = base.copyWith(
        trimStart: const Duration(seconds: 2),
        trimEnd: const Duration(seconds: 20),
        cuts: const [
          CutRange(start: Duration(seconds: 8), end: Duration(seconds: 10)),
        ],
      );

      expect(project.hasSequence, isFalse);
      expect(project.resolvedSequence, hasLength(2));
      expect(project.keptDuration, const Duration(seconds: 16));
    });

    test('an explicit order wins over the cuts', () {
      final project = base.copyWith(
        cuts: const [
          CutRange(start: Duration(seconds: 8), end: Duration(seconds: 10)),
        ],
        sequence: const [
          SourceSegment(start: Duration.zero, end: Duration(seconds: 5)),
          SourceSegment(start: Duration.zero, end: Duration(seconds: 5)),
        ],
      );

      expect(project.resolvedSequence, hasLength(2));
      expect(project.keptDuration, const Duration(seconds: 10));
    });

    test('names every merged-in file once, in the order it appears', () {
      final project = base.copyWith(
        sequence: const [
          SourceSegment(start: Duration.zero, end: Duration(seconds: 5)),
          SourceSegment(
            start: Duration.zero,
            end: Duration(seconds: 5),
            sourcePath: '/tmp/b.mp4',
          ),
          SourceSegment(
            start: Duration(seconds: 6),
            end: Duration(seconds: 9),
            sourcePath: '/tmp/b.mp4',
          ),
        ],
      );

      expect(project.extraSources, ['/tmp/b.mp4']);
    });

    test('an untouched project stays untouched', () {
      expect(base.isUntouched, isTrue);
      expect(
        base.copyWith(
          sequence: const [
            SourceSegment(start: Duration.zero, end: Duration(seconds: 1)),
          ],
        ).isUntouched,
        isFalse,
      );
    });
  });

  group('encoder', () {
    test('one continuous stretch is seeked, not filtered', () {
      final args = encoder.videoArgs(
        base.copyWith(trimStart: const Duration(seconds: 2)),
        '/tmp/out.mp4',
        null,
      );

      expect(args, contains('-ss'));
      expect(graphOf(args), isNot(contains('concat')));
      expect(inputsOf(args), ['/tmp/base.mp4']);
    });

    test('a repeated moment is trimmed twice and concatenated', () {
      final args = encoder.videoArgs(
        base.copyWith(
          sequence: const [
            SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
            SourceSegment(
              start: Duration(seconds: 2),
              end: Duration(seconds: 4),
            ),
          ],
        ),
        '/tmp/out.mp4',
        null,
      );
      final graph = graphOf(args);

      // The seek is gone: the graph owns the timing once it concatenates.
      expect(args, isNot(contains('-ss')));
      expect(graph, contains('trim=start=0.000:end=4.000'));
      expect(graph, contains('trim=start=2.000:end=4.000'));
      expect(graph, contains('concat=n=2:v=1:a=1'));
    });

    test('a merged file becomes its own input and is trimmed from it', () {
      final args = encoder.videoArgs(
        base.copyWith(
          sequence: const [
            SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
            SourceSegment(
              start: Duration.zero,
              end: Duration(seconds: 6),
              sourcePath: '/tmp/b.mp4',
            ),
          ],
        ),
        '/tmp/out.mp4',
        null,
      );
      final graph = graphOf(args);

      expect(inputsOf(args), ['/tmp/base.mp4', '/tmp/b.mp4']);
      expect(graph, contains('[1:v]trim=start=0.000:end=6.000'));
      expect(graph, contains('[1:a]atrim=start=0.000:end=6.000'));
    });

    test('the burned-in overlay lands after every source input', () {
      final args = encoder.videoArgs(
        base.copyWith(
          sequence: const [
            SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
            SourceSegment(
              start: Duration.zero,
              end: Duration(seconds: 6),
              sourcePath: '/tmp/b.mp4',
            ),
          ],
        ),
        '/tmp/out.mp4',
        '/tmp/overlay.png',
      );

      // base, merged clip, overlay — so the overlay is input 2.
      expect(inputsOf(args), [
        '/tmp/base.mp4',
        '/tmp/b.mp4',
        '/tmp/overlay.png',
      ]);
      expect(graphOf(args), contains('[base][2:v]overlay=0:0[v]'));
    });
  });
}
