import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/services.dart';

import '../../data/models/edit_layer.dart';
import '../../data/models/edit_project.dart';
import '../../data/models/layer_move.dart';
import '../../data/models/source_segment.dart';
import '../utils/error_text.dart';
import '../utils/url_utils.dart';

/// The result of a render attempt.
sealed class EncodeResult {
  const EncodeResult();
}

class EncodeSuccess extends EncodeResult {
  const EncodeSuccess(this.outputPath);
  final String outputPath;
}

class EncodeFailure extends EncodeResult {
  const EncodeFailure(this.message, {this.isUnavailable = false});
  final String message;

  /// True when the encoder itself is missing, as opposed to the render going
  /// wrong — the UI offers to share the original instead.
  final bool isUnavailable;
}

/// Singleton wrapper around FFmpeg.
///
/// Everything the tool rail changes — trim, canvas, speed, look, audio, the
/// burned-in overlay — is applied here in one pass, so an export is a single
/// re-encode rather than a chain of intermediate files.
class EncoderService {
  static final EncoderService _instance = EncoderService._internal();
  factory EncoderService() => _instance;
  EncoderService._internal();

  bool? _available;

  /// Whether an encoder is present in this build. Probed once.
  Future<bool> get isAvailable async {
    if (_available != null) return _available!;
    try {
      final session = await FFmpegKit.execute('-version');
      _available = ReturnCode.isSuccess(await session.getReturnCode());
    } on MissingPluginException {
      _available = false;
    } on Exception {
      _available = false;
    }
    return _available!;
  }

  /// Render [project] to [outputPath]. [overlayPath], when given, is a
  /// transparent PNG the size of the canvas that gets composited on top.
  Future<EncodeResult> render(
    EditProject project,
    String outputPath, {
    String? overlayPath,
    MediaKind kind = MediaKind.video,
    void Function(double progress)? onProgress,
  }) async {
    if (!await isAvailable) {
      return const EncodeFailure(
        'This build has no encoder, so edits cannot be rendered.',
        isUnavailable: true,
      );
    }

    final args = kind == MediaKind.audio
        ? _audioArgs(project, outputPath)
        : project.layers.isEmpty && !project.isMultiPanel
        ? videoArgs(project, outputPath, overlayPath)
        : compositeArgs(project, outputPath, overlayPath);

    try {
      final session = await FFmpegKit.executeWithArgumentsAsync(
        args,
        null,
        null,
        (statistics) {
          final total = project.outputDuration.inMilliseconds;
          if (total <= 0) return;
          onProgress?.call((statistics.getTime() / total).clamp(0.0, 1.0));
        },
      );

      final code = await session.getReturnCode();
      if (ReturnCode.isSuccess(code)) {
        if (!await File(outputPath).exists()) {
          return const EncodeFailure('The render produced no file.');
        }
        onProgress?.call(1);
        return EncodeSuccess(outputPath);
      }

      if (ReturnCode.isCancel(code)) {
        return const EncodeFailure('Export canceled.');
      }

      final log = await session.getOutput();
      return EncodeFailure(
        ErrorText.humanize(_lastError(log), fallback: 'The render failed.'),
      );
    } on Exception catch (e) {
      return EncodeFailure(
        ErrorText.humanize(e, fallback: 'The render failed.'),
      );
    }
  }

  Future<void> cancel() => FFmpegKit.cancel();

  /// Pull the sound out of a video into a file of its own.
  ///
  /// A bed brought in from a video would otherwise keep a whole video decoder
  /// alive to play a track nobody can see — on a phone already running one
  /// decoder per clip and one per layer, that is the cheapest decoder in the
  /// edit to get rid of. Copies the stream where it can and only re-encodes
  /// when the container will not take it.
  Future<String?> extractAudio(String sourcePath, String outputPath) async {
    if (!await isAvailable) return null;
    if (!await File(sourcePath).exists()) return null;

    final existing = File(outputPath);
    if (await existing.exists()) return outputPath;

    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i', sourcePath,
        // No picture, and the track is taken as it is unless it cannot be.
        '-vn',
        '-c:a', 'aac',
        '-b:a', '192k',
        '-movflags', '+faststart',
        outputPath,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) return null;
      return await existing.exists() ? outputPath : null;
    } on Exception {
      return null;
    }
  }

  // ---- Command building ----

  /// The single-clip graph: no layers, no split grid.
  ///
  /// Visible for testing alongside [compositeArgs] — the running order is
  /// resolved into trims and a concat here, and that is worth checking without
  /// an encoder present.
  List<String> videoArgs(
    EditProject project,
    String outputPath,
    String? overlayPath,
  ) {
    final (width, height) = project.canvas;
    final base = _baseStreams(project, wantAudio: !project.muted);
    final filters = <String>[
      // Fill the canvas, then crop the overflow — the design's smart-crop
      // behaviour without a subject tracker.
      'scale=$width:$height:force_original_aspect_ratio=increase',
      'crop=$width:$height',
      if (project.speed != 1.0)
        'setpts=${(1 / project.speed).toStringAsFixed(6)}*PTS',
      if (project.reversed) 'reverse',
      // Blocks that grade themselves have already done it, and grading the
      // result again would grade them twice.
      if (!project.hasClipLooks) ..._lookFilters(project.look),
      'format=yuv420p',
    ];

    final hasOverlay = overlayPath != null;
    // The overlay is appended after every source input, so its index depends
    // on how many files the running order pulled in.
    final overlayIndex = base.inputCount;
    final videoChain = hasOverlay
        ? '[${base.video}]${filters.join(',')}[base];'
              '[base][$overlayIndex:v]overlay=0:0[v]'
        : '[${base.video}]${filters.join(',')}[v]';

    final audioFilters = _audioFilters(project);
    final hasAudio = !project.muted;
    final filterComplex = [
      ...base.filters,
      videoChain,
      if (hasAudio && audioFilters.isNotEmpty)
        '[${base.audio}]${audioFilters.join(',')}[a]',
    ].join(';');

    return [
      '-y',
      // The seek sits before its input so the decoder starts near the cut —
      // unless the graph owns the timing instead.
      ...base.inputs,
      if (hasOverlay) ...['-i', overlayPath],
      '-filter_complex', filterComplex,
      '-map', '[v]',
      if (project.muted)
        '-an'
      else ...[
        '-map',
        audioFilters.isEmpty
            ? (base.isDirect ? '0:a?' : '[${base.audio}]')
            : '[a]',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
      ],
      '-c:v', 'libx264',
      '-preset', 'veryfast',
      '-crf', '20',
      '-movflags', '+faststart',
      outputPath,
    ];
  }

  /// How the source material enters the graph.
  ///
  /// One continuous stretch of one file is seeked directly (`-ss`/`-t`), which
  /// is much faster than filtering. Anything else — interior cuts, a repeated
  /// moment, a second video appended — drops the seek and trims every stretch
  /// out of its own input before concatenating them, because a filter's clock
  /// starts at whatever `-ss` left it at, and mixing the two makes every time
  /// in the graph a lie.
  _BaseStreams _baseStreams(EditProject project, {required bool wantAudio}) {
    final sequence = project.resolvedSequence;
    final extras = project.extraSources;
    final (width, height) = project.canvas;

    // A still has no timeline to seek into, so even one of them has to go
    // through the graph.
    final onlyStretch = sequence.length == 1 && extras.isEmpty
        ? sequence.first
        : null;
    // A block that asks for anything of its own — a level, a grade, its own
    // framing — has to go through the graph, which is where those are applied.
    // So does a still, which has no timeline to seek into.
    if (sequence.isEmpty || (onlyStretch != null && onlyStretch.isPlain)) {
      return _BaseStreams(
        inputs: [
          '-ss',
          _seconds(onlyStretch?.start ?? project.trimStart),
          '-t',
          _seconds(onlyStretch?.length ?? project.trimmedDuration),
          '-i',
          project.sourcePath,
        ],
        inputCount: 1,
        isDirect: true,
        filters: const [],
        video: '0:v',
        audio: '0:a',
      );
    }

    // How long each still has to be held for. A picture is decoded as one
    // looping frame, and `-t` is what stops it looping forever.
    final stillSpan = <String, Duration>{};
    for (final segment in sequence) {
      if (!segment.isPhoto) continue;
      final path = segment.sourcePath;
      if (path == null) continue;
      final held = stillSpan[path];
      if (held == null || segment.end > held) stillSpan[path] = segment.end;
    }

    // Input 0 is always the clip the editor was opened on; anything the
    // running order brought in follows, in the order it first appears.
    final inputs = <String>['-i', project.sourcePath];
    final indexOfSource = <String, int>{};
    for (final path in extras) {
      indexOfSource[path] = 1 + indexOfSource.length;
      final span = stillSpan[path];
      if (span != null) {
        inputs.addAll([
          '-loop',
          '1',
          '-framerate',
          '30',
          '-t',
          _seconds(span),
          '-i',
          path,
        ]);
      } else {
        inputs.addAll(['-i', path]);
      }
    }

    // concat refuses streams that disagree, and material from three sources
    // never agrees — so every block is squared up to the canvas, the frame
    // rate and one audio format before it gets there.
    //
    // Squaring up is also where a block's own framing is decided: fill the
    // canvas and crop the overhang, or fit the whole frame and letterbox it.
    // One export has one canvas, so this is the only sense in which a single
    // clip can keep a shape of its own.
    String fitVideo(SourceSegment segment) => segment.letterbox
        ? 'scale=$width:$height:force_original_aspect_ratio=decrease,'
              'pad=$width:$height:(ow-iw)/2:(oh-ih)/2:color=black,'
              'setsar=1,fps=30'
        : 'scale=$width:$height:force_original_aspect_ratio=increase,'
              'crop=$width:$height,setsar=1,fps=30';

    const fitAudio =
        'aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo';

    // A block that grades itself does it here; the whole-piece grade then
    // steps aside downstream, or the graded blocks would be graded twice.
    final graded = project.hasClipLooks;

    final filters = <String>[];
    final videoParts = <String>[];
    final audioParts = <String>[];

    for (var i = 0; i < sequence.length; i++) {
      final segment = sequence[i];
      final input = segment.isBase ? 0 : indexOfSource[segment.sourcePath]!;
      final from = _seconds(segment.start);
      final to = _seconds(segment.end);

      final look = graded
          ? _lookFilters(segment.look ?? project.look)
          : const <String>[];

      filters.add(
        '[$input:v]trim=start=$from:end=$to,setpts=PTS-STARTPTS,'
        '${fitVideo(segment)}'
        '${look.isEmpty ? '' : ',${look.join(',')}'}'
        ',format=yuv420p[cv$i]',
      );
      videoParts.add('[cv$i]');

      if (wantAudio) {
        if (segment.isPhoto) {
          // A picture brings no sound; the concat still needs a pair, so it
          // gets exactly as much silence as it is on screen for.
          filters.add(
            'anullsrc=r=44100:cl=stereo,'
            'atrim=duration=${_seconds(segment.length)},'
            'asetpts=PTS-STARTPTS[ca$i]',
          );
        } else {
          final gain = segment.volume;
          filters.add(
            '[$input:a]atrim=start=$from:end=$to,asetpts=PTS-STARTPTS,'
            '$fitAudio'
            '${gain == 1 ? '' : ',volume=${gain.toStringAsFixed(3)}'}'
            '[ca$i]',
          );
        }
        audioParts.add('[ca$i]');
      }
    }

    // Interleave video and audio so concat reads them as pairs.
    final pairs = <String>[];
    for (var i = 0; i < sequence.length; i++) {
      pairs.add(videoParts[i]);
      if (wantAudio) pairs.add(audioParts[i]);
    }

    filters.add(
      '${pairs.join()}concat=n=${sequence.length}:v=1:'
      'a=${wantAudio ? 1 : 0}[bv]${wantAudio ? '[ba]' : ''}',
    );

    return _BaseStreams(
      inputs: inputs,
      inputCount: 1 + extras.length,
      isDirect: false,
      filters: filters,
      video: 'bv',
      audio: 'ba',
    );
  }

  /// Build the graph for a composited edit: split panels, floating overlays,
  /// and audio beds, all in one pass.
  ///
  /// Panels are painted onto a canvas with `overlay` rather than assembled
  /// with `xstack`, because overlay takes an explicit position per input —
  /// which is what lets a three-up layout put one wide panel over two narrow
  /// ones, and lets a layer appear partway through via `enable`.
  ///
  /// Visible for testing: the graph is pure string building, so it can be
  /// checked without an encoder present.
  List<String> compositeArgs(
    EditProject project,
    String outputPath,
    String? overlayPath,
  ) {
    final (width, height) = project.canvas;
    final cells = project.layout.cells;

    // The base clip is always the first panel.
    final panels = <EditLayer?>[
      null,
      ...project.panels,
    ].take(cells.length).toList();

    final base = _baseStreams(project, wantAudio: !project.muted);

    final inputs = <String>[];
    final filters = <String>[...base.filters];
    final audioLabels = <String>[];

    // The base clip and anything its running order merged in, with trims and
    // interior cuts already resolved by [_baseStreams].
    inputs.addAll(base.inputs);

    // Every other layer becomes its own input, trimmed to its own region.
    final extras = [
      ...project.panels,
      ...project.overlays,
      ...project.audioBeds,
    ];
    for (final layer in extras) {
      if (layer.kind == MediaKind.photo) {
        // A picture has nothing to seek into: it is decoded as one looping
        // frame and `-t` is what stops it looping forever.
        inputs.addAll([
          '-loop',
          '1',
          '-framerate',
          '30',
          '-t',
          _seconds(layer.trimmedDuration),
          '-i',
          layer.sourcePath,
        ]);
        continue;
      }
      inputs.addAll([
        '-ss',
        _seconds(layer.trimStart),
        '-t',
        _seconds(layer.trimmedDuration),
        '-i',
        layer.sourcePath,
      ]);
    }
    final indexOf = <String, int>{
      for (var i = 0; i < extras.length; i++) extras[i].id: i + base.inputCount,
    };

    // A canvas to paint onto, long enough for the whole timeline.
    filters.add(
      'color=c=black:s=${width}x$height:r=30:'
      'd=${_seconds(project.timelineDuration)}[bg]',
    );

    var stage = 'bg';
    for (var i = 0; i < panels.length; i++) {
      final layer = panels[i];
      // A layout can hold more cells than there are clips to fill them.
      if (i > 0 && layer == null) continue;

      final (fx, fy, fw, fh) = cells[i];
      final cellW = (width * fw).round();
      final cellH = (height * fh).round();
      final input = layer == null ? base.video : '${indexOf[layer.id]}:v';
      final offset = layer?.offset ?? Duration.zero;
      final delayed = offset > Duration.zero;

      // Fit the whole frame into the cell and letterbox the remainder, rather
      // than filling and cropping. A split screen usually holds clips shot at
      // different ratios, and cropping each to a shared cell shape cuts the
      // sides off every one that does not match. This mirrors BoxFit.contain
      // in the preview, so what is arranged is what renders.
      filters.add(
        '[$input]scale=$cellW:$cellH:force_original_aspect_ratio=decrease,'
        'pad=$cellW:$cellH:(ow-iw)/2:(oh-ih)/2:color=black'
        '${delayed ? ',setpts=PTS+${_seconds(offset)}/TB' : ''}'
        '[p$i]',
      );
      filters.add(
        '[$stage][p$i]overlay=${(width * fx).round()}:${(height * fy).round()}'
        '${delayed ? ":enable='gte(t,${_seconds(offset)})'" : ''}'
        ':eof_action=pass[s$i]',
      );
      stage = 's$i';
    }

    // Floating picture-in-picture layers sit on top of the grid.
    for (var i = 0; i < project.overlays.length; i++) {
      final layer = project.overlays[i];
      final delayed = layer.offset > Duration.zero;
      final moves = layer.moves.where((m) => !m.isEmpty).take(_maxMoves);
      final look = _lookFilters(layer.look ?? '');

      // The delay comes first so that `t` further down the chain is time in
      // the finished piece — which is the clock the moves were written
      // against, and the only one the overlay's own expressions can agree
      // with.
      final delay = delayed ? 'setpts=PTS+${_seconds(layer.offset)}/TB,' : '';

      final String sizing;
      if (moves.isEmpty) {
        sizing = 'scale=${(width * layer.scale).round()}:-2';
      } else {
        // Re-evaluated every frame, which is what lets it grow and shrink.
        // Both sides are forced even: an odd dimension is a yuv420p error
        // waiting for the one clip whose aspect happens to land on it.
        final w = _animate('$width*${_fixed(layer.scale)}', moves, (m) {
          return '$width*${_fixed(m.scale)}';
        });
        sizing = "scale=w='trunc(($w)/2)*2':h='trunc((($w)/a)/2)*2':eval=frame";
      }

      filters.add(
        '[${indexOf[layer.id]}:v]$delay$sizing'
        '${look.isEmpty ? '' : ',${look.join(',')}'}'
        '[o$i]',
      );

      // Positioned by its centre, matching how it is dragged in the preview.
      // `w` and `h` are this frame's size, so a layer that is growing stays
      // centred on the point rather than creeping off it.
      final x = _animate('$width*${_fixed(layer.x)}', moves, (m) {
        return '$width*${_fixed(m.x)}';
      });
      final y = _animate('$height*${_fixed(layer.y)}', moves, (m) {
        return '$height*${_fixed(m.y)}';
      });

      filters.add(
        "[$stage][o$i]overlay=x='($x)-w/2':y='($y)-h/2'"
        '${delayed ? ":enable='gte(t,${_seconds(layer.offset)})'" : ''}'
        ':eof_action=pass[q$i]',
      );
      stage = 'q$i';
    }

    // Grade and speed apply to the finished composite, not to one panel.
    final tail = <String>[
      if (project.speed != 1.0)
        'setpts=${(1 / project.speed).toStringAsFixed(6)}*PTS',
      if (!project.hasClipLooks) ..._lookFilters(project.look),
      'format=yuv420p',
    ];
    filters.add('[$stage]${tail.join(',')}[comp]');
    stage = 'comp';

    // The text and image layer, and the free-tier watermark.
    if (overlayPath != null) {
      final overlayIndex = base.inputCount + extras.length;
      filters.add('[$stage][$overlayIndex:v]overlay=0:0[v]');
      stage = 'v';
    }

    // ---- Audio ----
    if (!project.muted) {
      filters.add(
        '[${base.audio}]volume=${project.volume.toStringAsFixed(2)},'
        'aresample=async=1[bavol]',
      );
      audioLabels.add('bavol');
    }
    for (final layer in extras) {
      if (!layer.isAudible) continue;
      final index = indexOf[layer.id];
      final delay = layer.offset.inMilliseconds;
      filters.add(
        '[$index:a]'
        '${delay > 0 ? 'adelay=$delay|$delay,' : ''}'
        'volume=${layer.volume.toStringAsFixed(2)},aresample=async=1'
        '[a$index]',
      );
      audioLabels.add('a$index');
    }

    final hasAudio = audioLabels.isNotEmpty;
    if (hasAudio) {
      // normalize=0 keeps every layer at the level it was set to, instead of
      // amix quietly dividing everything by the number of inputs.
      final mixed = audioLabels.length == 1 ? audioLabels.first : 'amixed';
      if (audioLabels.length > 1) {
        filters.add(
          '${audioLabels.map((l) => '[$l]').join()}'
          'amix=inputs=${audioLabels.length}:duration=longest:normalize=0'
          '[amixed]',
        );
      }
      filters.add(
        project.speed != 1.0
            ? '[$mixed]atempo='
                  '${project.speed.clamp(0.5, 2.0).toStringAsFixed(3)}[aout]'
            : '[$mixed]anull[aout]',
      );
    }

    return [
      '-y',
      ...inputs,
      if (overlayPath != null) ...['-i', overlayPath],
      '-filter_complex',
      filters.join(';'),
      '-map',
      '[$stage]',
      if (hasAudio) ...[
        '-map',
        '[aout]',
        '-c:a',
        'aac',
        '-b:a',
        '160k',
      ] else
        '-an',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-movflags',
      '+faststart',
      '-t',
      _seconds(project.outputDuration),
      outputPath,
    ];
  }

  List<String> _audioArgs(EditProject project, String outputPath) {
    final filters = _audioFilters(project);
    return [
      '-y',
      '-ss',
      _seconds(project.trimStart),
      '-t',
      _seconds(project.trimmedDuration),
      '-i',
      project.sourcePath,
      if (filters.isNotEmpty) ...['-af', filters.join(',')],
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      outputPath,
    ];
  }

  List<String> _audioFilters(EditProject project) => [
    // atempo is only valid between 0.5 and 2.0; the presets stay inside it.
    if (project.speed != 1.0)
      'atempo=${project.speed.clamp(0.5, 2.0).toStringAsFixed(3)}',
    if (project.reversed) 'areverse',
    if (project.volume != 1.0) 'volume=${project.volume.toStringAsFixed(2)}',
  ];

  /// The Look presets, as grades rather than LUT files so no assets ship.
  /// How many moves one layer's expressions will carry.
  ///
  /// Each move wraps the expression it starts from and mentions it twice, so
  /// the string doubles per move. Four is more choreography than anything on a
  /// phone needs and keeps the graph readable when it has to be debugged.
  static const int _maxMoves = 4;

  static String _fixed(double value) => value.toStringAsFixed(5);

  /// Wrap [base] so it travels to each move's target and, if the move says so,
  /// comes home again.
  ///
  /// Written as one expression rather than as cut-up segments because that is
  /// what makes it *travel*: three pieces placed by hand would each sit still.
  /// Each move starts from whatever the moves before it left behind, so the
  /// whole list reads as one continuous piece of movement.
  String _animate(
    String base,
    Iterable<LayerMove> moves,
    String Function(LayerMove move) targetOf,
  ) {
    var expr = base;

    for (final move in moves) {
      final from = _seconds(move.start);
      final to = _seconds(move.end);
      final span = (move.length.inMilliseconds / 1000).toStringAsFixed(3);
      final target = targetOf(move);
      // 0 at the start of the move, 1 at the end.
      final through = '((t-$from)/$span)';

      expr = switch ((move.style, move.andBack)) {
        // Out over the first half and home over the second, so one range
        // covers both legs.
        (MoveStyle.glide, true) =>
          'if(between(t,$from,$to),'
              '($expr)+(($target)-($expr))*(2*min($through,1-$through)),'
              '($expr))',
        (MoveStyle.glide, false) =>
          'if(lt(t,$from),($expr),'
              'if(lt(t,$to),'
              '($expr)+(($target)-($expr))*$through,'
              '($target)))',
        // A jump is simply there for the range, and not before or after.
        (MoveStyle.jump, true) => 'if(between(t,$from,$to),($target),($expr))',
        (MoveStyle.jump, false) => 'if(lt(t,$from),($expr),($target))',
      };
    }

    return expr;
  }

  List<String> _lookFilters(String look) => switch (look) {
    'Film 400' => ['eq=contrast=1.08:saturation=0.85:gamma=1.05'],
    'Punch' => ['eq=contrast=1.2:saturation=1.35'],
    'Mono' => ['hue=s=0', 'eq=contrast=1.1'],
    _ => const [],
  };

  static String _seconds(Duration value) =>
      (value.inMilliseconds / 1000).toStringAsFixed(3);

  /// FFmpeg's failure is usually the last line worth showing.
  static String _lastError(String? log) {
    if (log == null || log.trim().isEmpty) return 'The render failed.';
    final lines = log
        .trim()
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    return lines.isEmpty ? 'The render failed.' : lines.last.trim();
  }
}

/// How the source material reaches the filter graph.
///
/// Either the decoder was seeked straight to the trim (fast, one continuous
/// stretch of one file), or every stretch in the running order was trimmed out
/// and concatenated into new labels.
class _BaseStreams {
  const _BaseStreams({
    required this.inputs,
    required this.inputCount,
    required this.isDirect,
    required this.filters,
    required this.video,
    required this.audio,
  });

  /// Complete input arguments — seeks and `-i` for every file the running
  /// order draws on, base clip first.
  final List<String> inputs;

  /// How many `-i` entries [inputs] holds, so whatever is appended after them
  /// knows its own index.
  final int inputCount;

  /// True when the decoder was seeked and no concat graph was needed.
  final bool isDirect;

  /// Filters that must run before anything else uses [video] or [audio].
  final List<String> filters;

  /// Stream labels, without brackets — '0:v' or 'bv'.
  final String video;
  final String audio;
}
