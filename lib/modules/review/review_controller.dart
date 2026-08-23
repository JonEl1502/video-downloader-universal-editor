import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

import '../../core/services/screen_awake.dart';
import '../../data/models/edit_project.dart';
import '../../data/models/library_item.dart';
import '../../data/models/source_segment.dart';
import '../editor/editor_controller.dart';

/// Plays the edit as it will render, before anything is rendered.
///
/// The editor's preview shows the *source* — one file, playing straight
/// through, with the cuts drawn on the timeline rather than taken out. That is
/// the right thing while you are working and the wrong thing when you are
/// about to commit: it is the only view in the app that never shows the piece
/// the way an audience would see it. This walks the running order instead —
/// every block, in order, across every file it draws on.
class ReviewController extends GetxController {
  EditorController get _editor => Get.find<EditorController>();

  late final EditProject project;
  late final LibraryItem item;

  /// One player per distinct file, kept for the life of the screen: a merged
  /// piece jumps between them at every join, and reopening a file at each join
  /// would stall playback for exactly as long as it takes to notice.
  final Map<String, VideoPlayerController> _players = {};

  /// Opens in flight, so two callers asking for the same file at once wait on
  /// one decoder rather than racing to build two.
  final Map<String, Future<VideoPlayerController?>> _opening = {};

  /// Set once the screen is gone, so a file that finishes opening after that
  /// is disposed rather than leaked.
  bool _closed = false;

  /// Drives the clock while a still is on screen. A picture has no player of
  /// its own, so something has to count the seconds it is held for.
  Timer? _hold;

  final RxBool isReady = false.obs;
  final RxnString loadError = RxnString();
  final RxBool playing = false.obs;

  /// Which block of the running order is on screen.
  final RxInt blockIndex = 0.obs;

  /// How far through the whole piece, as a fraction.
  final RxDouble progress = 0.0.obs;

  /// Time elapsed in the finished piece, not in the file being played.
  final Rx<Duration> elapsed = Duration.zero.obs;

  List<SourceSegment> get order => project.resolvedSequence;

  Duration get total => project.keptDuration;

  /// Null while a still is on screen — there is nothing playing then.
  VideoPlayerController? get player {
    final block = _current;
    if (block == null || block.isPhoto) return null;
    return _playerFor(block.sourcePath);
  }

  /// The picture being held, if the running order is on one.
  String? get stillPath {
    final block = _current;
    return block != null && block.isPhoto ? block.sourcePath : null;
  }

  SourceSegment? get _current {
    final blocks = order;
    if (blocks.isEmpty) return null;
    return blocks[blockIndex.value.clamp(0, blocks.length - 1)];
  }

  /// Runtime of every block before the one playing.
  Duration get _elapsedBefore => order
      .take(blockIndex.value)
      .fold(Duration.zero, (sum, s) => sum + s.length);

  @override
  void onInit() {
    super.onInit();
    project = _editor.project;
    item = _editor.item;
    unawaited(ScreenAwake().acquire());
    unawaited(_open());
  }

  /// Which file a block plays from. Null means the one the edit was opened on.
  String _pathOf(SourceSegment block) => block.sourcePath ?? project.sourcePath;

  /// Every file the running order needs a decoder for, in the order it first
  /// needs one. Stills are drawn by the widget, not opened by a player.
  List<String> get _sourcePaths {
    final paths = <String>[];
    for (final block in order) {
      if (block.isPhoto) continue;
      final path = _pathOf(block);
      if (!paths.contains(path)) paths.add(path);
    }
    return paths;
  }

  /// Start on the first block and open the rest behind the picture.
  ///
  /// Opening every file up front meant the screen sat on a spinner for as long
  /// as the slowest decoder took, times however many files the piece drew on —
  /// which for a piece made of three clips is most of why it felt like it had
  /// to build something first. Only the first block is needed to start.
  Future<void> _open() async {
    if (order.isEmpty) {
      loadError.value = 'There is nothing to play — the whole clip is cut.';
      return;
    }

    final first = order.first;
    if (!first.isPhoto && await _sourceFor(_pathOf(first)) == null) {
      loadError.value = 'That clip could not be opened.';
      return;
    }

    isReady.value = true;
    await _startBlock(0);

    // The rest open while the first block is already playing. A join that
    // arrives before its file is ready waits on the same future rather than
    // starting a second open.
    unawaited(_warmRest());
  }

  Future<void> _warmRest() async {
    for (final path in _sourcePaths) {
      if (_closed) return;
      await _sourceFor(path);
    }
  }

  /// The player for [path], opening it if this is the first time it is asked
  /// for. Repeat callers share one open rather than starting another.
  Future<VideoPlayerController?> _sourceFor(String path) {
    final ready = _players[path];
    if (ready != null) return Future<VideoPlayerController?>.value(ready);
    return _opening.putIfAbsent(path, () => _openSource(path));
  }

  Future<VideoPlayerController?> _openSource(String path) async {
    if (!await File(path).exists()) return null;

    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
      await controller.setLooping(false);
      // Everything is silent but the block on screen, so a join does not
      // arrive as two clips talking over each other.
      await controller.setVolume(0);
    } on Exception {
      await controller.dispose();
      return null;
    }

    if (_closed) {
      await controller.dispose();
      return null;
    }

    controller.addListener(_onTick);
    _players[path] = controller;
    return controller;
  }

  VideoPlayerController? _playerFor(String? sourcePath) =>
      _players[sourcePath ?? project.sourcePath];

  Future<void> _startBlock(int index) async {
    final blocks = order;
    if (index < 0 || index >= blocks.length) return;

    final previous = _current;
    blockIndex.value = index;
    final segment = blocks[index];

    // Stop and silence whatever was playing, in case the join crosses into a
    // different file.
    if (previous != null && previous.sourcePath != segment.sourcePath) {
      final old = _playerFor(previous.sourcePath);
      await old?.pause();
      await old?.setVolume(0);
    }

    _hold?.cancel();
    _hold = null;

    if (segment.isPhoto) {
      // Held on screen for its own length, then the order moves on.
      _stillStarted = elapsed.value;
      if (playing.value) _startHold(segment.length);
      return;
    }

    // A block whose file is still opening waits on it here; the stage
    // shows its spinner for that moment and nothing else stalls.
    final controller = await _sourceFor(_pathOf(segment));
    if (controller == null) {
      loadError.value = 'One of the clips is no longer on this device.';
      return;
    }

    // The order may have moved on while that was opening.
    if (blockIndex.value != index) return;

    await controller.seekTo(segment.start);
    await controller.setVolume(project.muted ? 0 : project.volume.clamp(0, 1));
    if (playing.value) await controller.play();
  }

  /// Where the clock stood when the still on screen came up.
  Duration _stillStarted = Duration.zero;

  void _startHold(Duration length) {
    const tick = Duration(milliseconds: 100);
    var held = Duration.zero;

    _hold = Timer.periodic(tick, (timer) {
      held += tick;
      elapsed.value = _stillStarted + (held > length ? length : held);
      progress.value = total == Duration.zero
          ? 0
          : (elapsed.value.inMilliseconds / total.inMilliseconds).clamp(
              0.0,
              1.0,
            );
      if (held >= length) {
        timer.cancel();
        _hold = null;
        unawaited(_advance());
      }
    });
  }

  void _onTick() {
    final segment = _current;
    final controller = _playerFor(segment?.sourcePath);
    final value = controller?.value;
    if (segment == null || value == null || !value.isInitialized) return;

    // Another file's player also ticks; only the one on screen drives time.
    if (controller != player) return;

    playing.value = value.isPlaying;

    final into = value.position < segment.start
        ? Duration.zero
        : value.position - segment.start;
    final capped = into > segment.length ? segment.length : into;

    elapsed.value = _elapsedBefore + capped;
    progress.value = total == Duration.zero
        ? 0
        : (elapsed.value.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

    // A block ends at its own end time, which is a point inside the file
    // rather than the end of it.
    if (value.position >= segment.end ||
        (!value.isPlaying && value.position >= value.duration)) {
      unawaited(_advance());
    }
  }

  Future<void> _advance() async {
    final next = blockIndex.value + 1;
    if (next < order.length) {
      await _startBlock(next);
      return;
    }
    // The end of the piece: hold on the last frame rather than looping, so it
    // is obvious the review is over.
    _hold?.cancel();
    _hold = null;
    await player?.pause();
    playing.value = false;
    progress.value = 1;
    elapsed.value = total;
  }

  Future<void> togglePlay() async {
    final controller = player;
    if (controller == null) {
      // Sitting on a still: there is only the clock to start and stop.
      final block = _current;
      if (block == null) return;
      if (_hold != null) {
        _hold!.cancel();
        _hold = null;
        playing.value = false;
        return;
      }
      if (progress.value >= 1) {
        playing.value = true;
        await _startBlock(0);
        return;
      }
      playing.value = true;
      _stillStarted = elapsed.value;
      _startHold(block.length - (elapsed.value - _elapsedBefore));
      return;
    }

    if (controller.value.isPlaying) {
      await controller.pause();
      playing.value = false;
      return;
    }

    // Playing again from the end starts the piece over.
    if (progress.value >= 1) {
      playing.value = true;
      await _startBlock(0);
      return;
    }

    playing.value = true;
    await controller.play();
  }

  /// Jump to the start of a block — once material repeats, the running order
  /// is the only sensible thing to scrub by.
  Future<void> goToBlock(int index) async {
    await _startBlock(index);
    elapsed.value = _elapsedBefore;
    progress.value = total == Duration.zero
        ? 0
        : (elapsed.value.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
  }

  Future<void> pauseForSheet() async {
    _hold?.cancel();
    _hold = null;
    await player?.pause();
    playing.value = false;
  }

  void back() => Get.back<void>();

  @override
  void onClose() {
    _closed = true;
    unawaited(ScreenAwake().release());
    _hold?.cancel();
    for (final controller in _players.values) {
      controller.removeListener(_onTick);
      unawaited(controller.dispose());
    }
    _players.clear();
    super.onClose();
  }
}
