import 'package:all_video_downloader/core/services/encoder_service.dart';
import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:all_video_downloader/data/models/edit_layer.dart';
import 'package:all_video_downloader/data/models/edit_project.dart';
import 'package:flutter_test/flutter_test.dart';

EditLayer layer({
  required String id,
  LayerRole role = LayerRole.panel,
  Duration offset = Duration.zero,
  double volume = 1.0,
  bool muted = false,
  double scale = 0.34,
}) =>
    EditLayer(
      id: id,
      sourcePath: '/tmp/$id.mp4',
      kind: MediaKind.video,
      role: role,
      label: id,
      sourceDuration: const Duration(seconds: 30),
      offset: offset,
      volume: volume,
      muted: muted,
      scale: scale,
    );

/// The filter graph as one string, which is how FFmpeg reads it.
String graphOf(List<String> args) {
  final i = args.indexOf('-filter_complex');
  return i < 0 ? '' : args[i + 1];
}

void main() {
  final encoder = EncoderService();

  const base = EditProject(
    sourcePath: '/tmp/base.mp4',
    duration: Duration(seconds: 30),
  );

  test('a side-by-side split paints both clips onto one canvas', () {
    final project = base.copyWith(
      layout: CanvasLayout.sideBySide,
      layers: [layer(id: 'b')],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    // A 1080x1920 canvas split down the middle: two 540-wide cells.
    expect(graph, contains('color=c=black:s=1080x1920'));
    // Each clip is fitted whole into its cell and letterboxed, not cropped —
    // panels routinely hold clips shot at different ratios.
    expect(graph, contains('scale=540:1920:force_original_aspect_ratio=decrease'));
    expect(graph, contains('pad=540:1920'));
    expect(graph, isNot(contains('crop=540:1920')));
    // Second cell starts at the halfway point.
    expect(graph, contains('overlay=540:0'));
  });

  test('a four-up puts a clip in each quarter', () {
    final project = base.copyWith(
      layout: CanvasLayout.quad,
      layers: [layer(id: 'b'), layer(id: 'c'), layer(id: 'd')],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    for (final at in ['overlay=0:0', 'overlay=540:0', 'overlay=0:960',
        'overlay=540:960']) {
      expect(graph, contains(at), reason: at);
    }
  });

  test('every source keeps the level it was given', () {
    final project = base.copyWith(
      volume: 0.4,
      layers: [
        layer(id: 'bed', role: LayerRole.audio, volume: 0.25),
        layer(id: 'cam', role: LayerRole.overlay, volume: 1.5),
      ],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    expect(graph, contains('volume=0.40'));
    expect(graph, contains('volume=0.25'));
    expect(graph, contains('volume=1.50'));
    // Without normalize=0, amix quietly divides everything by the input count
    // and every level set by hand becomes a lie.
    expect(graph, contains('amix=inputs=3:duration=longest:normalize=0'));
  });

  test('a muted source is left out of the mix entirely', () {
    final project = base.copyWith(
      muted: true,
      layers: [layer(id: 'bed', role: LayerRole.audio, muted: true)],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    expect(graph, isNot(contains('amix')));
    expect(
      encoder.compositeArgs(project, '/tmp/out.mp4', null),
      contains('-an'),
    );
  });

  test('a late layer is delayed in both picture and sound', () {
    final project = base.copyWith(
      layout: CanvasLayout.sideBySide,
      layers: [layer(id: 'b', offset: const Duration(seconds: 4))],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    expect(graph, contains('setpts=PTS+4.000/TB'));
    expect(graph, contains("enable='gte(t,4.000)'"));
    expect(graph, contains('adelay=4000|4000'));
  });

  test('a floating overlay is placed by its centre, as it was dragged', () {
    final project = base.copyWith(
      layers: [layer(id: 'cam', role: LayerRole.overlay, scale: 0.25)],
    );
    final graph = graphOf(encoder.compositeArgs(project, '/tmp/out.mp4', null));

    // 25% of a 1080 canvas.
    expect(graph, contains('scale=270:-2'));
    expect(graph, contains('-w/2'));
    expect(graph, contains('-h/2'));
  });

  test('the timeline runs to the longest thing on it', () {
    final project = base.copyWith(
      layers: [layer(id: 'late', offset: const Duration(seconds: 25))],
    );
    // 25s in plus a 30s clip outlasts the 30s base.
    expect(project.timelineDuration, const Duration(seconds: 55));
  });

  group('a still layer', () {
    test('is looped and bounded rather than seeked into', () {
      const photo = EditLayer(
        id: 'still',
        sourcePath: '/tmp/logo.png',
        kind: MediaKind.photo,
        role: LayerRole.overlay,
        label: 'logo',
        sourceDuration: Duration(seconds: 3),
      );

      final args = EncoderService().compositeArgs(
        const EditProject(
          sourcePath: '/tmp/base.mp4',
          duration: Duration(seconds: 30),
          layers: [photo],
        ),
        '/tmp/out.mp4',
        null,
      );

      final at = args.indexOf('/tmp/logo.png');
      expect(at, greaterThan(0));
      // A picture has nothing to seek into.
      expect(args.sublist(at - 7, at), contains('-loop'));
      expect(args.sublist(at - 7, at), isNot(contains('-ss')));
    });
  });
}
