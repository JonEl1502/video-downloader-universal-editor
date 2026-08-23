import 'package:all_video_downloader/core/services/encoder_service.dart';
import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:all_video_downloader/data/models/edit_layer.dart';
import 'package:all_video_downloader/data/models/edit_project.dart';
import 'package:all_video_downloader/data/models/layer_move.dart';
import 'package:flutter_test/flutter_test.dart';

String graphOf(List<String> args) {
  final i = args.indexOf('-filter_complex');
  return i < 0 ? '' : args[i + 1];
}

void main() {
  const move = LayerMove(
    start: Duration(seconds: 2),
    end: Duration(seconds: 6),
    x: 0.2,
    y: 0.8,
    scale: 0.8,
  );

  EditLayer layer({List<LayerMove> moves = const []}) => EditLayer(
    id: 'pip',
    sourcePath: '/tmp/pip.mp4',
    kind: MediaKind.video,
    role: LayerRole.overlay,
    label: 'pip',
    sourceDuration: const Duration(seconds: 10),
    x: 0.5,
    y: 0.5,
    scale: 0.3,
    moves: moves,
  );

  group('where it sits', () {
    test('nothing happens before the move starts', () {
      final at = layer(moves: [move]).placementAt(const Duration(seconds: 1));
      expect(at.x, closeTo(0.5, 0.001));
      expect(at.scale, closeTo(0.3, 0.001));
    });

    test('it is all the way there halfway through a there-and-back', () {
      final at = layer(moves: [move]).placementAt(const Duration(seconds: 4));
      expect(at.x, closeTo(0.2, 0.001));
      expect(at.y, closeTo(0.8, 0.001));
      expect(at.scale, closeTo(0.8, 0.001));
    });

    test('and home again by the end', () {
      final at = layer(moves: [move]).placementAt(const Duration(seconds: 6));
      expect(at.x, closeTo(0.5, 0.001));
      expect(at.scale, closeTo(0.3, 0.001));
    });

    test('a move that does not come back stays put afterwards', () {
      final one = layer(moves: [move.copyWith(andBack: false)]);
      expect(
        one.placementAt(const Duration(seconds: 9)).x,
        closeTo(0.2, 0.001),
      );
      // And is only partway there in the middle.
      expect(
        one.placementAt(const Duration(seconds: 4)).x,
        closeTo(0.35, 0.001),
      );
    });

    test('a jump is there for the range and nowhere else', () {
      final one = layer(moves: [move.copyWith(style: MoveStyle.jump)]);
      expect(
        one.placementAt(const Duration(seconds: 3)).x,
        closeTo(0.2, 0.001),
      );
      expect(
        one.placementAt(const Duration(seconds: 7)).x,
        closeTo(0.5, 0.001),
      );
    });

    test('a second move carries on from where the first left it', () {
      final two = layer(
        moves: [
          move.copyWith(andBack: false),
          const LayerMove(
            start: Duration(seconds: 7),
            end: Duration(seconds: 9),
            x: 0.9,
            y: 0.1,
            scale: 0.5,
            andBack: false,
          ),
        ],
      );
      expect(
        two.placementAt(const Duration(seconds: 9)).x,
        closeTo(0.9, 0.001),
      );
    });
  });

  group('the graph', () {
    EditProject project(EditLayer l) => EditProject(
      sourcePath: '/tmp/base.mp4',
      duration: const Duration(seconds: 30),
      layers: [l],
    );

    test('a still layer is sized once, not per frame', () {
      final graph = graphOf(
        EncoderService().compositeArgs(
          project(layer()),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, contains('scale=324:-2'));
      expect(graph, isNot(contains('eval=frame')));
    });

    test('a moving layer is re-sized and re-placed every frame', () {
      final graph = graphOf(
        EncoderService().compositeArgs(
          project(layer(moves: [move])),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, contains('eval=frame'));
      expect(graph, contains('between(t,2.000,6.000)'));
      // Positioned by its centre off this frame's size, so a growing layer
      // stays centred rather than creeping.
      expect(graph, contains('-w/2'));
      expect(graph, contains('-h/2'));
      // Even dimensions: an odd one is a yuv420p error waiting to happen.
      expect(graph, contains('trunc('));
    });

    test('a jump reads as a switch, not a journey', () {
      final graph = graphOf(
        EncoderService().compositeArgs(
          project(layer(moves: [move.copyWith(style: MoveStyle.jump)])),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(graph, contains('between(t,2.000,6.000)'));
      expect(graph, isNot(contains('min(')));
    });

    test('the delay comes before the sizing, so t is time in the piece', () {
      // A move is written against the finished piece's clock; if the layer
      // were sized before being delayed, its own clock would be used instead.
      final graph = graphOf(
        EncoderService().compositeArgs(
          project(
            layer(moves: [move]).copyWith(offset: const Duration(seconds: 3)),
          ),
          '/tmp/out.mp4',
          null,
        ),
      );

      expect(
        graph.indexOf('setpts=PTS+3.000/TB'),
        lessThan(graph.indexOf('eval=frame')),
      );
    });
  });
}
