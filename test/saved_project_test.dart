import 'package:all_video_downloader/data/models/edit_layer.dart';
import 'package:all_video_downloader/data/models/saved_project.dart';
import 'package:all_video_downloader/data/models/source_segment.dart';
import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final when = DateTime.utc(2026, 8, 22, 9, 30);

  SavedProject project({
    List<SourceSegment>? clips,
    List<EditLayer> layers = const [],
    String look = 'Neutral',
    String? text,
    double speed = 1.0,
  }) => SavedProject(
    itemPath: '/tmp/base.mp4',
    title: 'Base',
    updatedAt: when,
    clips:
        clips ??
        const [SourceSegment(start: Duration.zero, end: Duration(seconds: 30))],
    layers: layers,
    look: look,
    overlayText: text,
    speed: speed,
    playhead: const Duration(seconds: 7),
  );

  group('round trip', () {
    test('an edit survives being written down and read back', () {
      final saved = project(
        clips: const [
          SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
          SourceSegment(
            start: Duration.zero,
            end: Duration(seconds: 6),
            sourcePath: '/tmp/other.mp4',
            volume: 0.4,
            look: 'Mono',
            letterbox: true,
          ),
        ],
        layers: const [
          EditLayer(
            id: 'a',
            sourcePath: '/tmp/pip.mp4',
            kind: MediaKind.video,
            role: LayerRole.overlay,
            label: 'pip',
            sourceDuration: Duration(seconds: 12),
            offset: Duration(seconds: 2),
            trimEnd: Duration(seconds: 5),
            look: 'Punch',
            muted: true,
          ),
        ],
        look: 'Film 400',
        text: 'HELLO',
      );

      final back = SavedProject.fromJson(saved.toJson());

      expect(back.clips, saved.clips);
      expect(back.playhead, const Duration(seconds: 7));
      expect(back.look, 'Film 400');
      expect(back.overlayText, 'HELLO');

      final layer = back.layers.single;
      expect(layer.id, 'a');
      expect(layer.offset, const Duration(seconds: 2));
      expect(layer.trimEnd, const Duration(seconds: 5));
      expect(layer.look, 'Punch');
      expect(layer.muted, isTrue);
    });

    test('a layer that never had an end keeps taking its source length', () {
      const layer = EditLayer(
        id: 'b',
        sourcePath: '/tmp/pip.mp4',
        kind: MediaKind.video,
        role: LayerRole.panel,
        label: 'pip',
        sourceDuration: Duration(seconds: 9),
      );

      final back = EditLayer.fromJson(layer.toJson());
      expect(back.trimEnd, const Duration(seconds: 9));
    });

    test('an unreadable record is refused, not half-loaded', () {
      expect(
        () => SavedProject.fromJson(const {'title': 'no path'}),
        throwsA(anything),
      );
    });
  });

  group('worth keeping', () {
    test('one untouched clip is not a project', () {
      // Otherwise the list fills with every video anyone ever glanced at.
      expect(project().isWorthKeeping, isFalse);
    });

    test('a second clip is', () {
      expect(
        project(
          clips: const [
            SourceSegment(start: Duration.zero, end: Duration(seconds: 4)),
            SourceSegment(
              start: Duration(seconds: 4),
              end: Duration(seconds: 9),
            ),
          ],
        ).isWorthKeeping,
        isTrue,
      );
    });

    test('so is a grade, a layer, or anything typed on it', () {
      expect(project(look: 'Mono').isWorthKeeping, isTrue);
      expect(project(text: 'TITLE').isWorthKeeping, isTrue);
      expect(project(speed: 2).isWorthKeeping, isTrue);
      expect(
        project(
          clips: const [
            SourceSegment(
              start: Duration.zero,
              end: Duration(seconds: 30),
              volume: 0.5,
            ),
          ],
        ).isWorthKeeping,
        isTrue,
      );
    });
  });
}
