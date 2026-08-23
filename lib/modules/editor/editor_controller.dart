import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../../app/controllers/session_controller.dart';
import '../../app/routes/app_routes.dart';
import '../../core/services/encoder_service.dart';
import '../../core/services/file_service.dart';
import '../../core/services/project_service.dart';
import '../../core/services/screen_awake.dart';
import '../../core/services/thumbnail_service.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/strings.dart';
import '../../core/utils/url_utils.dart';
import '../../data/models/edit_layer.dart';
import '../../data/models/layer_move.dart';
import '../../data/models/edit_project.dart';
import '../../data/models/library_item.dart';
import '../../data/models/saved_project.dart';
import '../../data/models/source_segment.dart';
import '../../app/widgets/app_notice.dart';
import '../../app/widgets/confirm_delete.dart';
import '../../core/utils/error_text.dart';
import '../shell/shell_controller.dart';
import 'editor_panels.dart';
import 'widgets/editor_preview.dart';
import 'widgets/project_clips_sheet.dart';
import 'widgets/pick_media_sheet.dart';

/// The editor, over a real file.
///
/// Playback, duration and the playhead all come from the platform player, and
/// every tool writes into one [EditProject] that the export renders in a single
/// pass. Watermark and canvas come from the session, so the Pro pill in the app
/// header changes what this screen shows and what it produces.
class EditorController extends GetxController {
  final SessionController _session = Get.find<SessionController>();
  final ShellController _shell = Get.find<ShellController>();

  /// A selection shorter than this is not worth exporting.
  static const Duration _minSelection = Duration(milliseconds: 500);

  late final LibraryItem item;

  /// One player per distinct file the running order draws on, opened once and
  /// kept for the life of the screen.
  ///
  /// A piece built from three clips jumps between them at every join, and
  /// reopening a file at each join would stall for exactly as long as it takes
  /// to notice. The clip the editor was opened on is simply the first entry.
  final Map<String, VideoPlayerController> _sources = {};

  /// Drives the clock while a still is on screen. A picture has no player of
  /// its own, so something has to count the seconds it is held for.
  Timer? _hold;

  final RxBool isReady = false.obs;
  final RxnString loadError = RxnString();
  final RxBool playing = false.obs;
  final Rx<Duration> position = Duration.zero.obs;
  final Rx<Duration> duration = Duration.zero.obs;

  final Rx<EditorTool> tool = EditorTool.trim.obs;

  /// Trim handles, in source time.
  final Rx<Duration> trimStart = Duration.zero.obs;
  final Rx<Duration> trimEnd = Duration.zero.obs;

  final RxString look = 'Neutral'.obs;
  final RxDouble speed = 1.0.obs;
  final RxBool muted = false.obs;
  final RxDouble volume = 1.0.obs;
  final RxnString overlayText = RxnString();

  /// Placed layers live in normalised canvas space (0–1), the same coordinates
  /// the renderer burns them into, so the preview cannot drift from the export.
  final RxDouble textX = 0.5.obs;
  final RxDouble textY = 0.5.obs;
  final RxDouble textScale = 1.0.obs;

  final RxnString overlayImagePath = RxnString();
  final RxDouble imageX = 0.5.obs;
  final RxDouble imageY = 0.28.obs;
  final RxDouble imageScale = 0.35.obs;

  /// Which layer shows its bounds and takes the size chips.
  final Rx<ActiveLayer> activeLayer = ActiveLayer.none.obs;

  // ---- Clips ----

  /// The piece, stated as the blocks that make it, in the order they play.
  ///
  /// This is materialised the moment a file opens — a row of one — rather than
  /// derived from a trim. That is what stops the whole video being permanently
  /// selected: at rest nothing is in hand, tapping a block picks it up, and a
  /// cut turns one block into two that can be picked up separately.
  final RxList<SourceSegment> clips = <SourceSegment>[].obs;

  /// Which block is in hand. Null is the resting state.
  final RxnInt selectedClipIndex = RxnInt();

  /// Holding several clips at once rather than one.
  ///
  /// Off by default because one clip is what almost every edit acts on, and a
  /// mode that is always on makes the common case cost an extra tap. On, a
  /// hold adds to the set instead of replacing it.
  final RxBool multiSelect = false.obs;

  /// The clips in hand while [multiSelect] is on, as indices into [clips].
  final RxList<int> marked = <int>[].obs;

  /// Every clip currently in hand — the marked set, or the single selection.
  List<int> get heldClips {
    if (multiSelect.value && marked.isNotEmpty) {
      return marked.where((i) => i >= 0 && i < clips.length).toList()..sort();
    }
    final one = selectedClipIndex.value;
    if (one == null || one >= clips.length) return const [];
    return [one];
  }

  bool isMarked(int index) => multiSelect.value && marked.contains(index);

  void toggleMultiSelect() {
    multiSelect.value = !multiSelect.value;
    if (!multiSelect.value) {
      marked.clear();
      return;
    }
    // Carry whatever was already in hand into the new mode, so turning it on
    // is never a step backwards.
    final one = selectedClipIndex.value;
    if (one != null) marked.assignAll([one]);
  }

  void markClip(int index) {
    if (index < 0 || index >= clips.length) return;
    if (marked.contains(index)) {
      marked.remove(index);
    } else {
      marked.add(index);
    }
    selectedClipIndex.value = marked.isEmpty ? null : marked.last;
  }

  /// Fold the clips in hand back into one, where they are neighbours cut from
  /// the same file.
  ///
  /// The other half of the cut: having split a clip to grade or level part of
  /// it, this is how you undo that without losing the rest of the edit.
  void joinMarked() {
    final held = heldClips;
    if (held.length < 2) {
      AppNotice.show('Hold two clips or more to join them.', isError: true);
      return;
    }
    for (var i = 1; i < held.length; i++) {
      if (held[i] != held[i - 1] + 1) {
        AppNotice.show('Only neighbours can be joined.', isError: true);
        return;
      }
    }

    final first = clips[held.first];
    for (final i in held) {
      final clip = clips[i];
      if (clip.sourcePath != first.sourcePath || clip.isPhoto) {
        AppNotice.show(
          'Only pieces of the same clip can be joined.',
          isError: true,
        );
        return;
      }
      if (i > held.first && clip.start != clips[i - 1].end) {
        AppNotice.show('Those pieces are not back to back.', isError: true);
        return;
      }
    }

    final joined = first.copyWith(end: clips[held.last].end);
    clips.replaceRange(held.first, held.last + 1, [joined]);
    marked.clear();
    _showClip(held.first);
    AppNotice.show('Joined into one clip.');
  }

  /// Every clip in hand, onto layers of its own.
  Future<void> _liftMarked() async {
    for (final index in heldClips.reversed) {
      await liftClipToLayer(index, above: true);
    }
    marked.clear();
  }

  /// Everything in hand, off the track.
  void deleteMarked() {
    final held = heldClips;
    if (held.isEmpty) return;
    if (held.length >= clips.length) {
      AppNotice.show('The piece needs at least one clip.', isError: true);
      return;
    }

    unawaited(
      ConfirmDelete.show(
        title: '',
        heading: 'Remove ${held.length} clips?',
        body:
            'They come out of the running order. The files themselves are '
            'untouched.',
        confirmLabel: 'Remove',
        onConfirm: () async {
          for (final index in held.reversed) {
            if (index < clips.length) clips.removeAt(index);
          }
          marked.clear();
          _showClip((held.first - 1).clamp(0, clips.length - 1));
          await _pruneSources();
        },
      ),
    );
  }

  /// True while a cut is being placed inside the held block.
  final RxBool isCutting = false.obs;

  /// The cut being placed, in output time — the clock the clip track draws on.
  final Rx<Duration> cutStart = Duration.zero.obs;
  final Rx<Duration> cutEnd = Duration.zero.obs;

  /// How much of the held block a fresh cut takes before it is dragged.
  static const Duration _newCutLength = Duration(seconds: 2);

  /// Shorter than this is not a piece of film, it is a rounding error.
  static const Duration _minGrain = Duration(milliseconds: 40);

  /// How long a still is held when one is dropped into the running order.
  static const Duration _stillHold = Duration(seconds: 3);

  /// What the transport plays: the whole piece, or just what is in hand.
  ///
  /// Two different questions get asked of an edit — does the piece work, and
  /// does this one clip work — and they need different playback. Playing all
  /// runs the running order end to end with every layer live over it; playing
  /// what is held loops that one thing so you can watch it until you have
  /// decided about it.
  final Rx<PlayScope> scope = PlayScope.all.obs;

  /// While set, only this layer is audible. Checking a bed or a reaction means
  /// hearing it, and hearing it means silencing everything else.
  final RxnString soloLayerId = RxnString();

  /// How far through the finished piece the playhead is. Playback runs the
  /// source file straight, so this is where that lands in the running order.
  final Rx<Duration> outputPosition = Duration.zero.obs;

  /// Which block the preview believes it is playing. Held rather than derived
  /// because a block can appear twice, and its source time cannot say which
  /// time round it is. Observable because which file is on screen follows from
  /// it, and the preview has to rebuild when that changes.
  final RxInt _cursor = 0.obs;

  /// Frames across each source the piece draws on, keyed by path, drawn behind
  /// the clips. Filled in after playback is up, because they are nice-to-have
  /// and slow — a clip with none is a plain block until they arrive.
  final RxMap<String, List<String>> filmstrips = <String, List<String>>{}.obs;

  List<String> stripFor(String? path) =>
      filmstrips[path ?? item.path] ?? const [];

  /// How long the file behind a clip runs — which is not the clip's own
  /// length once it has been cut, and is what its frames are spaced across.
  Duration sourceLengthOf(String? path) =>
      _sources[path ?? item.path]?.value.duration ?? duration.value;

  final TextEditingController overlayField = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final Uuid _uuid = const Uuid();

  // ---- Layers ----

  /// Everything stacked on the base clip: split panels, floating overlays,
  /// audio beds. The base clip is not in here — it is always panel zero.
  final RxList<EditLayer> layers = <EditLayer>[].obs;

  final Rx<CanvasLayout> layout = CanvasLayout.single.obs;

  /// Which layer the panels are acting on. Null means the base clip.
  final RxnString selectedLayerId = RxnString();

  /// A player per visible layer, so the preview shows the real composite
  /// rather than a diagram of one.
  final Map<String, VideoPlayerController> _layerPlayers = {};

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is! LibraryItem) {
      loadError.value = 'Nothing to edit.';
      return;
    }
    item = args;
    // Held for the whole screen, not just while playing: judging a frame is
    // sitting still and looking at it, which is exactly what the idle timer
    // reads as nobody being there.
    unawaited(ScreenAwake().acquire());
    _open();
  }

  Future<void> _open() async {
    if (!item.isPlayable) {
      // A photo has no timeline; the canvas, look and text tools still apply.
      isReady.value = true;
      return;
    }

    if (!await File(item.path).exists()) {
      loadError.value = 'That file is no longer on this device.';
      return;
    }

    final controller = await _openSource(item.path);
    if (controller == null) {
      loadError.value = 'This file could not be opened for playback.';
      return;
    }

    duration.value = controller.value.duration;
    trimEnd.value = controller.value.duration;
    // One block covering the whole file: the clip, not a selection of it.
    clips.assignAll([
      SourceSegment(start: Duration.zero, end: controller.value.duration),
    ]);

    // Anything left here last time replaces that, and the playhead goes back
    // to the frame it was on.
    await _restore();

    if (!playing.value) {
      await controller.play();
      playing.value = true;
    }
    isReady.value = true;
    _watchForChanges();
  }

  // ---- Saved work ----

  ProjectService get _projects => Get.find<ProjectService>();

  /// True once the edit has been read back, so the autosave cannot fire on the
  /// half-built state it passes through on the way.
  bool _restored = false;

  Timer? _saveSoon;

  Future<void> _restore() async {
    final saved = _projects.forItem(item.path);
    _restored = true;
    if (saved == null || saved.clips.isEmpty) return;

    // Every file the saved order draws on has to be open before the order
    // means anything; one that has since been deleted takes its blocks with
    // it rather than leaving a hole that cannot be played.
    final blocks = <SourceSegment>[];
    for (final clip in saved.clips) {
      final path = clip.sourcePath;
      if (path == null || clip.isPhoto) {
        if (path != null && !await File(path).exists()) continue;
        blocks.add(clip);
        continue;
      }
      if (await _openSource(path) == null) continue;
      blocks.add(clip);
    }
    if (blocks.isEmpty) return;

    clips.assignAll(blocks);
    look.value = saved.look;
    speed.value = saved.speed;
    muted.value = saved.muted;
    volume.value = saved.volume;
    reversed.value = saved.reversed;
    overlayText.value = saved.overlayText;
    overlayField.text = saved.overlayText ?? '';
    textX.value = saved.textX;
    textY.value = saved.textY;
    textScale.value = saved.textScale;
    imageX.value = saved.imageX;
    imageY.value = saved.imageY;
    imageScale.value = saved.imageScale;
    layout.value =
        CanvasLayout.values.firstWhereOrNull(
          (l) => l.name == saved.layoutName,
        ) ??
        CanvasLayout.single;

    final still = saved.overlayImagePath;
    if (still != null && await File(still).exists()) {
      overlayImagePath.value = still;
    }

    for (final layer in saved.layers) {
      if (!await File(layer.sourcePath).exists()) continue;
      layers.add(layer);
      await _openLayerPlayer(layer);
    }

    _session.setRatio(saved.ratio);
    await seekOutput(saved.playhead);
    await _applyMix();
    AppNotice.show('Picked up where you left off.');
  }

  /// Write the edit down shortly after it stops changing.
  ///
  /// Debounced rather than immediate: a drag along the track is a hundred
  /// changes in a second, and a hundred writes with it would be felt.
  void _watchForChanges() {
    void mark(_) => _saveLater();
    ever<Object?>(clips, mark);
    ever<Object?>(layers, mark);
    ever<Object?>(look, mark);
    ever<Object?>(speed, mark);
    ever<Object?>(volume, mark);
    ever<Object?>(muted, mark);
    ever<Object?>(reversed, mark);
    ever<Object?>(layout, mark);
    ever<Object?>(overlayText, mark);
    ever<Object?>(overlayImagePath, mark);
  }

  void _saveLater() {
    if (!_restored) return;
    _saveSoon?.cancel();
    _saveSoon = Timer(const Duration(milliseconds: 700), () {
      unawaited(saveNow());
    });
  }

  /// The edit as it stands, written down.
  Future<void> saveNow() async {
    if (!_restored || clips.isEmpty) return;
    await _projects.save(
      SavedProject(
        itemPath: item.path,
        title: item.title,
        updatedAt: DateTime.now(),
        clips: clips.toList(),
        layers: layers.toList(),
        look: look.value,
        ratio: ratio,
        speed: speed.value,
        muted: muted.value,
        volume: volume.value,
        reversed: reversed.value,
        layoutName: layout.value.name,
        overlayText: overlayText.value,
        textX: textX.value,
        textY: textY.value,
        textScale: textScale.value,
        overlayImagePath: overlayImagePath.value,
        imageX: imageX.value,
        imageY: imageY.value,
        imageScale: imageScale.value,
        playhead: outputPosition.value,
      ),
    );
  }

  /// Open a file the running order needs, or hand back the player it already
  /// has. Everything a clip can be added from goes through here, so a clip
  /// that reaches the track is by definition one the preview can show.
  Future<VideoPlayerController?> _openSource(String path) async {
    final existing = _sources[path];
    if (existing != null) return existing;
    if (!await File(path).exists()) return null;

    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
    } on Exception {
      await controller.dispose();
      return null;
    }

    await controller.setLooping(false);
    await controller.setVolume(muted.value ? 0 : volume.value.clamp(0, 1));
    await controller.setPlaybackSpeed(speed.value);
    controller.addListener(_onPlayerTick);
    _sources[path] = controller;

    unawaited(_loadFilmstrip(path, controller.value.duration));
    return controller;
  }

  Future<void> _loadFilmstrip(String path, Duration length) async {
    final frames = await ThumbnailService().filmstrip(path, length);
    if (frames.isNotEmpty) filmstrips[path] = frames;
  }

  /// Push one frame through a player that has never played.
  ///
  /// `initialize` and `seekTo` set a position but do not necessarily decode
  /// anything, so the texture stays empty and the layer reads as missing until
  /// something else happens to start it — which is why a floating clip only
  /// appeared after navigating away and back. A play/pause of a few frames
  /// forces the decode and it is on screen the moment it is added.
  Future<void> _primeFrame(VideoPlayerController controller) async {
    final at = controller.value.position;
    try {
      await controller.play();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      await controller.pause();
      await controller.seekTo(at);
    } on Exception {
      // Only the first frame is at stake; the layer still renders on export.
    }
  }

  /// Which file a block plays from. Null means the one the editor opened.
  String _pathOf(SourceSegment block) => block.sourcePath ?? item.path;

  /// The file the editor was opened on.
  VideoPlayerController? get player => _sources[item.path];

  /// Whatever the playhead is sitting on — which is not always the base clip
  /// any more. Null while a still is up, because a picture has no player.
  VideoPlayerController? get activePlayer {
    final block = _cursorClip;
    if (block == null || block.isPhoto) return null;
    return _sources[_pathOf(block)];
  }

  /// The picture being held, if the running order is on one.
  String? get stillPath {
    final block = _cursorClip;
    return block != null && block.isPhoto ? _pathOf(block) : null;
  }

  /// Drop players for files nothing on the track uses any more. A decoder per
  /// file is not free, and an edit can churn through a lot of them.
  Future<void> _pruneSources() async {
    final wanted = {item.path, for (final clip in clips) _pathOf(clip)};
    for (final path in _sources.keys.toList()) {
      if (wanted.contains(path)) continue;
      final controller = _sources.remove(path);
      controller?.removeListener(_onPlayerTick);
      await controller?.dispose();
    }
  }

  /// Playback drives the playhead, and the running order is what it follows.
  ///
  /// Every source is listened to, but only the one under the playhead is
  /// asked the time — the others are paused and their ticks say nothing.
  void _onPlayerTick() {
    // The tail runs the clock itself; the paused base track must not drag it
    // back to where the running order ended.
    if (_inTail) return;

    final value = activePlayer?.value;
    if (value == null || !value.isInitialized) return;

    position.value = value.position;
    if (!_switching) playing.value = value.isPlaying;

    // The player ticks far faster than anything on screen can usefully
    // change, and every tick used to rebuild the whole editor. Publishing at
    // 25 a second is smooth to the eye and a fraction of the work.
    final at = _outputNow();
    if ((at - outputPosition.value).abs() >= _playheadGrain ||
        at == Duration.zero) {
      outputPosition.value = at;
    }

    if (value.isPlaying) _followOrder(value.position);

    // The layers have their own clock; the tick only starts and stops it —
    // and never mid-join, where the incoming file is momentarily paused and
    // stopping them there is exactly the bug this clock exists to avoid.
    if (_switching) return;
    if (value.isPlaying) {
      _startLayerClock();
    } else {
      _stopLayerClock();
    }
  }

  void _startLayerClock() {
    if (_layerClock != null || layers.isEmpty) return;
    _layerClock = Timer.periodic(_syncGrain, (_) {
      if (layers.isEmpty) {
        _stopLayerClock();
        return;
      }
      unawaited(_syncLayers(outputPosition.value));
    });
  }

  void _stopLayerClock() {
    _layerClock?.cancel();
    _layerClock = null;
  }

  /// How far the playhead has to move before it is worth redrawing.
  static const Duration _playheadGrain = Duration(milliseconds: 40);

  /// How often the layers are pulled back into line with the playhead.
  static const Duration _syncGrain = Duration(milliseconds: 220);

  bool _syncing = false;

  /// Drives the layers while the piece plays.
  ///
  /// They used to be nudged from the source player's tick, which meant they
  /// only kept up while a source was ticking — not across a join, not over a
  /// still, and not for the first fifth of a second after pressing play. A
  /// layer that missed its window then sat there stopped. Their own clock owes
  /// nothing to any one file.
  Timer? _layerClock;

  /// True while playback is crossing a join.
  ///
  /// The outgoing file is paused before the incoming one starts, and the tick
  /// in between would otherwise read that gap as "stopped" — which paused
  /// every layer over the join and left the piece playing with its layers
  /// dead until the next sync came round.
  bool _switching = false;

  SourceSegment? get _cursorClip {
    if (clips.isEmpty) return null;
    return clips[_cursor.value.clamp(0, clips.length - 1)];
  }

  /// Where the playhead sits in the finished piece right now.
  Duration _outputNow() {
    final order = clips;
    if (order.isEmpty) return Duration.zero;
    final at = _cursor.value.clamp(0, order.length - 1);

    var elapsed = Duration.zero;
    for (var i = 0; i < at; i++) {
      elapsed += order[i].length;
    }

    final block = order[at];
    if (block.isPhoto) return elapsed + _held;
    final into = position.value - block.start;
    if (into.isNegative) return elapsed;
    return elapsed + (into > block.length ? block.length : into);
  }

  /// How far into the still on screen the hold has counted.
  Duration _held = Duration.zero;

  /// Keep playback inside the running order.
  ///
  /// When the head runs off the end of the block it is in, it is sent to the
  /// top of the next one — whichever file that block comes from. The preview
  /// therefore plays the piece, not the file, which is the only way a clip
  /// added before or after this one can be seen at all.
  void _followOrder(Duration source) {
    final order = clips;
    if (order.isEmpty) return;

    // Playing what is held keeps the head inside it and sends it back to the
    // top when it runs out, so the thing under judgement plays over and over
    // rather than once.
    final window = loopWindow;
    if (window != null && outputPosition.value >= window.$2) {
      unawaited(seekOutput(window.$1));
      return;
    }

    final at = _cursor.value.clamp(0, order.length - 1);
    if (source < order[at].end) return;

    if (at + 1 < order.length) {
      unawaited(_jumpToClip(at + 1));
      return;
    }

    // The order is done, but a layer may not be. Hold the last frame and let
    // the clock carry on until there is genuinely nothing left playing.
    if (playDuration > pieceDuration) {
      unawaited(activePlayer?.pause());
      outputPosition.value = pieceDuration;
      _startTail();
      return;
    }

    unawaited(_jumpToClip(0));
  }

  /// The stretch playback is confined to, in output time. Null plays the lot.
  (Duration, Duration)? get loopWindow {
    if (scope.value != PlayScope.selection) return null;

    final layer = selectedLayer;
    if (layer != null) return (layer.offset, layer.end);

    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return null;
    final start = clipStartTime(index);
    return (start, start + clips[index].length);
  }

  /// Move the playhead to the top of block [index], swapping sources if that
  /// is what the join needs.
  Future<void> _jumpToClip(int index) async {
    if (index < 0 || index >= clips.length) return;

    final wasPlaying = playing.value;
    final previous = _cursorClip;
    final block = clips[index];

    _switching = true;
    _stopTail();
    _cursor.value = index;
    _hold?.cancel();
    _hold = null;
    _held = Duration.zero;
    outputPosition.value = clipStartTime(index);

    // Stop whatever was on, in case the join crosses into a different file.
    final leaving = previous == null ? item.path : _pathOf(previous);
    if (leaving != _pathOf(block)) await _sources[leaving]?.pause();

    if (block.isPhoto) {
      if (wasPlaying) {
        _startHold(block.length);
        _startLayerClock();
      }
      _switching = false;
      await _resyncLayers();
      return;
    }

    final next = _sources[_pathOf(block)];
    if (next == null) {
      _switching = false;
      return;
    }
    position.value = block.start;
    await next.seekTo(block.start);
    await _applyMix();
    if (wasPlaying) await next.play();
    _switching = false;

    // Line the layers up here rather than waiting for the throttle: a join is
    // exactly when they are most likely to be wrong, and a fifth of a second
    // of a dead layer is plainly visible.
    await _resyncLayers();
  }

  /// Pull the layers back into line now, whatever the throttle thinks.
  Future<void> _resyncLayers() async {
    if (layers.isEmpty) return;
    // A sync already running has stale positions in hand; let it finish and
    // take the next slot rather than dropping this one.
    if (_syncing) {
      _stopLayerClock();
      _startLayerClock();
      return;
    }
    await _syncLayers(outputPosition.value);
  }

  /// Hold a still on screen for [length], then move the order on.
  void _startHold(Duration length) {
    const tick = Duration(milliseconds: 100);
    final from = _held;

    _hold?.cancel();
    _hold = Timer.periodic(tick, (timer) {
      _held = from + Duration(milliseconds: timer.tick * tick.inMilliseconds);
      if (_held >= length) {
        _held = length;
        timer.cancel();
        _hold = null;
        final at = _cursor.value.clamp(0, clips.length - 1);
        unawaited(_jumpToClip(at + 1 < clips.length ? at + 1 : 0));
        return;
      }
      outputPosition.value = _outputNow();
      if (layers.isNotEmpty) unawaited(_syncLayers(outputPosition.value));
    });
  }

  // ---- Header ----

  String get editTitle => Strings.truncate(item.title.toUpperCase(), 16);

  void backToLibrary() {
    _shell.showLibrary();
    Get.back<void>();
  }

  // ---- Preview ----

  bool get showWatermark => _session.showWatermark;

  String get ratio => _session.ratio.value;

  /// The finished piece's clock, not the open file's. Once the order draws on
  /// more than one file, the file's own time is a number about nothing.
  String get timecode =>
      '${Formatters.timecode(outputPosition.value)} / '
      '${Formatters.timecode(playDuration)}';

  bool get isPhoto => item.kind == MediaKind.photo;

  // ---- Transport ----

  /// Play the piece, end to end, with every layer live over it.
  Future<void> playAll() async {
    scope.value = PlayScope.all;
    await _applyMix();
    if (!playing.value) await togglePlay();
    // Straight away rather than on the next round of the clock: a layer that
    // starts a beat after the picture reads as broken.
    await _resyncLayers();
  }

  /// Play what is in hand, on a loop, until it is put down.
  Future<void> playHeld() async {
    final window = _heldWindow;
    if (window == null) {
      AppNotice.show('Hold a clip or a layer first.', isError: true);
      return;
    }

    scope.value = PlayScope.selection;
    await pauseAll();
    await seekOutput(window.$1);
    await _applyMix();
    await togglePlay();
  }

  (Duration, Duration)? get _heldWindow {
    final layer = selectedLayer;
    if (layer != null) return (layer.offset, layer.end);
    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return null;
    final start = clipStartTime(index);
    return (start, start + clips[index].length);
  }

  /// Silence everything but one layer, or let the whole mix through again.
  Future<void> toggleSolo() async {
    final layer = selectedLayer;
    if (layer == null) {
      AppNotice.show('Hold a layer to solo it.', isError: true);
      return;
    }
    soloLayerId.value = soloLayerId.value == layer.id ? null : layer.id;
    await _applyMix();
  }

  bool get isSoloed =>
      soloLayerId.value != null && soloLayerId.value == selectedLayerId.value;

  Future<void> togglePlay() async {
    if (playing.value) {
      await pauseAll();
      return;
    }

    final block = _cursorClip;
    if (block == null) return;
    playing.value = true;

    if (block.isPhoto) {
      _startHold(block.length);
      _startLayerClock();
      return;
    }

    final controller = activePlayer;
    if (controller == null) {
      playing.value = false;
      return;
    }
    // Landing past the end of the block is the usual way to arrive here;
    // play should carry the running order on rather than sit still.
    if (controller.value.position >= block.end) {
      await controller.seekTo(block.start);
    }
    await controller.play();
    _startLayerClock();
  }

  /// Stop everything: the file on screen, the ones waiting behind it, and the
  /// clock counting out a still.
  Future<void> pauseAll() async {
    _hold?.cancel();
    _hold = null;
    _stopTail();
    _stopLayerClock();
    playing.value = false;
    for (final controller in _sources.values) {
      if (controller.value.isPlaying) await controller.pause();
    }
  }

  /// Move the player on screen. [to] is in that file's own time.
  Future<void> seek(Duration to) async {
    final controller = activePlayer;
    if (controller == null) return;
    final limit = controller.value.duration.inMilliseconds;
    final clamped = Duration(
      milliseconds: to.inMilliseconds.clamp(0, limit).toInt(),
    );
    position.value = clamped;
    await controller.seekTo(clamped);
  }

  /// Scrubbing the clip track: [fraction] is 0–1 across the finished piece.
  Future<void> scrub(double fraction) async {
    if (playDuration == Duration.zero) return;
    await pauseAll();
    await seekOutput(playDuration * fraction.clamp(0, 1));
  }

  /// Put the playhead at [output] in the finished piece.
  ///
  /// Which block that lands in is a walk down the running order, and the file
  /// that block comes from is the one that gets seeked — so scrubbing across
  /// a join swaps what is on screen, exactly as playing across it does.
  Future<void> seekOutput(Duration output) async {
    final order = clips;
    if (order.isEmpty) return;

    _stopTail();

    // Past the end of the running order there is no block to seek into, only
    // layers still playing. The base track holds on its last frame.
    if (output >= pieceDuration && playDuration > pieceDuration) {
      final last = order.length - 1;
      final previous = _cursorClip;
      _cursor.value = last;
      outputPosition.value = output > playDuration ? playDuration : output;
      if (previous != null) await _sources[_pathOf(previous)]?.pause();
      if (playing.value) _startTail();
      return;
    }

    var elapsed = Duration.zero;
    for (var i = 0; i < order.length; i++) {
      final block = order[i];
      final last = i == order.length - 1;
      if (output <= elapsed + block.length || last) {
        final previous = _cursorClip;
        _cursor.value = i;
        outputPosition.value = output;

        var into = output - elapsed;
        if (into.isNegative) into = Duration.zero;
        if (into > block.length) into = block.length;

        if (previous != null && _pathOf(previous) != _pathOf(block)) {
          await _sources[_pathOf(previous)]?.pause();
        }

        if (block.isPhoto) {
          _held = into;
          return;
        }
        _held = Duration.zero;

        final controller = _sources[_pathOf(block)];
        if (controller == null) return;
        position.value = block.start + into;
        await controller.seekTo(block.start + into);
        return;
      }
      elapsed += block.length;
    }
  }

  // ---- Clips ----

  /// The running order as it renders.
  List<SourceSegment> get resolvedSequence => tidySequence(clips.toList());

  /// How long the running order runs. The ruler for laying clips out.
  Duration get pieceDuration => sequenceDuration(clips);

  /// How long there is anything to watch — the running order, or a layer that
  /// outlasts it, whichever ends later.
  ///
  /// Two clips side by side are rarely the same length, and the piece is not
  /// over while one of them is still playing. This is what the timeline is
  /// drawn against and what playback runs to; the export already used it, so
  /// before this the editor stopped short of what it rendered.
  Duration get playDuration {
    final track = pieceDuration;
    var longest = track;
    for (final layer in layers) {
      if (layer.end > longest) longest = layer.end;
    }
    return longest;
  }

  /// True while playback is past the end of the running order, with only
  /// layers left to play. Nothing is decoding the base track then, so the
  /// clock has to be run by hand.
  bool _inTail = false;
  Timer? _tail;

  void _startTail() {
    _tail?.cancel();
    _inTail = true;
    const tick = Duration(milliseconds: 100);

    _tail = Timer.periodic(tick, (timer) {
      outputPosition.value += tick;
      if (outputPosition.value >= playDuration) {
        _stopTail();
        unawaited(_jumpToClip(0));
        return;
      }
      if (layers.isNotEmpty) unawaited(_syncLayers(outputPosition.value));
    });
  }

  void _stopTail() {
    _tail?.cancel();
    _tail = null;
    _inTail = false;
  }

  /// Where block [index] starts in the finished piece.
  Duration clipStartTime(int index) {
    var elapsed = Duration.zero;
    for (var i = 0; i < index && i < clips.length; i++) {
      elapsed += clips[i].length;
    }
    return elapsed;
  }

  /// The block in hand, if any.
  SourceSegment? get selectedClip {
    final index = selectedClipIndex.value;
    if (index == null || index < 0 || index >= clips.length) return null;
    return clips[index];
  }

  /// Which block covers [output] in the finished piece.
  int? clipAtOutput(Duration output) {
    var elapsed = Duration.zero;
    for (var i = 0; i < clips.length; i++) {
      elapsed += clips[i].length;
      if (output < elapsed) return i;
    }
    return clips.isEmpty ? null : clips.length - 1;
  }

  /// Pick a block up, or put one down with null.
  ///
  /// Deliberately leaves the playhead alone. A tap on the track moves it to
  /// the tapped point and then lands here, and dragging the playhead to the
  /// clip's first frame afterwards would throw away the one thing the tap was
  /// for — you cannot place a cut in the middle of a clip you cannot aim at.
  /// The edits that *should* move it say so with [_showClip].
  void selectClip(int? index) {
    if (index == null) {
      selectedClipIndex.value = null;
      marked.clear();
      return;
    }
    if (index < 0 || index >= clips.length) return;

    if (multiSelect.value) {
      markClip(index);
      selectedLayerId.value = null;
      return;
    }

    selectedClipIndex.value = index;
    // One thing in hand at a time — a block and a layer take different tools.
    selectedLayerId.value = null;
  }

  /// Pick a block up and go to its first frame.
  ///
  /// For edits that rearrange the running order: what moved is what you want
  /// to see, and where the playhead used to be no longer means anything.
  void _showClip(int index) {
    selectClip(index);
    if (index < 0 || index >= clips.length) return;
    unawaited(pauseAll());
    unawaited(seekOutput(clipStartTime(index)));
  }

  /// Whether anything is in hand at all — a clip on the track, or a layer.
  bool get hasSelection =>
      selectedClipIndex.value != null ||
      selectedLayerId.value != null ||
      marked.isNotEmpty;

  /// Put down whatever is held, without touching the edit.
  ///
  /// Tapping the held clip again does this too, but only if you already know
  /// it will — and a selection you cannot see how to leave is a mode you are
  /// stuck in. This is the way out that says so.
  void clearSelection() {
    selectedClipIndex.value = null;
    marked.clear();
    selectedLayerId.value = null;
    activeLayer.value = ActiveLayer.none;
    // A loop and a solo both belong to what was held. Leaving either behind
    // would keep the piece playing four seconds of nothing, or silent.
    scope.value = PlayScope.all;
    soloLayerId.value = null;
    unawaited(_applyMix());
  }

  double get playheadFraction => fractionOfPiece(outputPosition.value);

  /// [value] is a time in the finished piece.
  double fractionOfPiece(Duration value) {
    final total = playDuration.inMilliseconds;
    if (total <= 0) return 0;
    return (value.inMilliseconds / total).clamp(0.0, 1.0);
  }

  // ---- Cutting ----

  /// Start placing a cut inside the block in hand.
  ///
  /// The cut opens at the top of that block and runs to the playhead, so
  /// pressing Cut and then Done — the shortest way through — divides it in
  /// exactly two. Dragging either end before Done is what makes three.
  Future<void> beginCut() async {
    await pauseAll();

    final index = selectedClipIndex.value ?? clipAtOutput(outputPosition.value);
    if (index == null || index < 0 || index >= clips.length) return;

    final clip = clips[index];
    if (clip.length < _minSelection * 2) {
      AppNotice.show('That clip is too short to cut.', isError: true);
      return;
    }

    selectedClipIndex.value = index;
    selectedLayerId.value = null;

    final from = clipStartTime(index);
    final to = from + clip.length;

    var mark = outputPosition.value;
    if (mark < from + _minSelection || mark > to - _minSelection) {
      mark = from + _newCutLength;
    }
    if (mark > to - _minSelection) {
      mark = from + Duration(microseconds: clip.length.inMicroseconds ~/ 2);
    }

    cutStart.value = from;
    cutEnd.value = mark;
    isCutting.value = true;
  }

  /// [fraction] is 0–1 across the finished piece; both ends stay inside the
  /// block being cut, because a cut divides one block rather than spanning
  /// several.
  void dragCutStart(double fraction) {
    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return;

    final lower = clipStartTime(index);
    var upper = cutEnd.value - _minSelection;
    if (upper < lower) upper = lower;

    var target = playDuration * fraction.clamp(0, 1);
    if (target < lower) target = lower;
    if (target > upper) target = upper;

    cutStart.value = target;
    unawaited(seekOutput(target));
  }

  void dragCutEnd(double fraction) {
    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return;

    final ceiling = clipStartTime(index) + clips[index].length;
    var floor = cutStart.value + _minSelection;
    if (floor > ceiling) floor = ceiling;

    var target = playDuration * fraction.clamp(0, 1);
    if (target > ceiling) target = ceiling;
    if (target < floor) target = floor;

    cutEnd.value = target;
    unawaited(seekOutput(target));
  }

  /// Done: turn the placed cut into real blocks, and go back to selecting.
  ///
  /// Cutting removes nothing. The stretch that was marked becomes a clip of
  /// its own and whatever sat either side of it becomes a clip of its own —
  /// each one selectable, movable, and liftable onto its own layer, which is
  /// the entire reason to cut something.
  void commitCut() {
    final index = selectedClipIndex.value;
    if (index == null || index < 0 || index >= clips.length) {
      isCutting.value = false;
      return;
    }

    final clip = clips[index];
    final origin = clipStartTime(index);
    final from = clip.start + (cutStart.value - origin);
    final to = clip.start + (cutEnd.value - origin);

    final pieces = [
      clip.copyWith(start: clip.start, end: from),
      clip.copyWith(start: from, end: to),
      clip.copyWith(start: to, end: clip.end),
    ].where((piece) => piece.length >= _minGrain).toList();

    isCutting.value = false;

    if (pieces.length < 2) {
      AppNotice.show('That cut would not divide the clip.', isError: true);
      return;
    }

    clips.replaceRange(index, index + 1, pieces);
    // Selecting is the resting state, and the piece just made is the one
    // about to be acted on.
    selectClip(index);
    AppNotice.show('Cut into ${pieces.length} clips.');
  }

  void cancelCut() => isCutting.value = false;

  /// Drag the front of a clip in or out. [deltaFraction] is of the piece.
  ///
  /// Every clip gets this, not just the one the editor opened on: a video
  /// merged in is a video, and there is no reason it should be the one piece
  /// of film in the edit whose ends cannot be moved.
  void dragClipStart(int index, double deltaFraction) {
    if (index < 0 || index >= clips.length) return;
    final clip = clips[index];

    // Against the ruler the track is actually drawn on, which is the whole
    // runtime — otherwise a drag moves the edge a different distance from the
    // one it looks like as soon as a layer outlasts the running order.
    final shift = playDuration * deltaFraction;
    var start = clip.start + shift;
    if (start.isNegative) start = Duration.zero;
    if (start > clip.end - _minGrain) start = clip.end - _minGrain;

    clips[index] = clip.copyWith(start: start);
  }

  void dragClipEnd(int index, double deltaFraction) {
    if (index < 0 || index >= clips.length) return;
    final clip = clips[index];

    final ceiling = clip.isPhoto
        ? clip.start + const Duration(minutes: 10)
        : sourceLengthOf(clip.sourcePath);

    final shift = playDuration * deltaFraction;
    var end = clip.end + shift;
    if (end > ceiling) end = ceiling;
    if (end < clip.start + _minGrain) end = clip.start + _minGrain;

    clips[index] = clip.copyWith(end: end);
  }

  /// Divide whatever is in hand at the playhead, in one tap.
  ///
  /// The two-handled cut is for marking out a stretch; this is for the far
  /// more common "not here, here" — and it works on a layer as readily as on
  /// a clip, because both are film.
  void splitAtPlayhead() {
    if (selectedLayer != null) {
      cutSelectedLayer();
      return;
    }

    final index = selectedClipIndex.value ?? clipAtOutput(outputPosition.value);
    if (index == null || index < 0 || index >= clips.length) return;

    final clip = clips[index];
    final into = outputPosition.value - clipStartTime(index);
    if (into <= _minGrain || into >= clip.length - _minGrain) {
      AppNotice.show(
        'Put the playhead inside a clip to split it.',
        isError: true,
      );
      return;
    }

    clips.replaceRange(index, index + 1, [
      clip.copyWith(end: clip.start + into),
      clip.copyWith(start: clip.start + into),
    ]);
    selectClip(index + 1);
    AppNotice.show('Split in two.');
  }

  // ---- Arranging ----

  /// Drop the block at [from] into position [to].
  void moveClip(int from, int to) {
    if (from < 0 || from >= clips.length) return;
    final target = to.clamp(0, clips.length - 1);
    if (target == from) return;

    final moved = clips.removeAt(from);
    clips.insert(target, moved);
    _showClip(target);
  }

  /// Slide the block in hand one place along the running order.
  void nudgeSelectedClip(int delta) {
    final index = selectedClipIndex.value;
    if (index == null) return;
    moveClip(index, index + delta);
  }

  /// Play the block in hand again, back to back with itself.
  void repeatSelectedClip() {
    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return;
    clips.insert(index + 1, clips[index]);
    _showClip(index + 1);
    AppNotice.show('Repeated.');
  }

  /// Drop the block in hand out of the piece, once that is confirmed.
  ///
  /// A cut takes seconds to make and a delete takes it back out of the piece
  /// with nothing to undo it, so it asks first — the same pause every other
  /// delete in the app takes.
  void deleteSelectedClip() {
    final index = selectedClipIndex.value;
    if (index == null || index >= clips.length) return;
    if (clips.length == 1) {
      AppNotice.show('The piece needs at least one clip.', isError: true);
      return;
    }

    final clip = clips[index];
    unawaited(
      ConfirmDelete.show(
        title: '',
        heading: 'Remove this clip?',
        body:
            '${clip.label ?? 'Clip ${index + 1}'} · '
            '${Formatters.duration(clip.length)} comes out of the running '
            'order. The file itself is untouched.',
        confirmLabel: 'Remove',
        onConfirm: () async {
          if (index >= clips.length) return;
          clips.removeAt(index);
          _showClip(index >= clips.length ? clips.length - 1 : index);
          await _pruneSources();
        },
      ),
    );
  }

  /// Take a layer off the stack, once that is confirmed.
  void deleteLayer(String id) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;

    unawaited(
      ConfirmDelete.show(
        title: '',
        heading: 'Remove this layer?',
        body:
            '${layer.label} comes off the piece. The file itself is '
            'untouched.',
        confirmLabel: 'Remove',
        onConfirm: () => removeLayer(id),
      ),
    );
  }

  /// Back to the file as it arrived: one block, nothing in hand.
  void resetClips() {
    clips.assignAll([SourceSegment(start: Duration.zero, end: duration.value)]);
    selectedClipIndex.value = null;
    isCutting.value = false;
    reversed.value = false;
    _cursor.value = 0;
    _held = Duration.zero;
    outputPosition.value = Duration.zero;
    unawaited(seek(Duration.zero));
    unawaited(_pruneSources());
  }

  /// Lift a block off the track and onto a layer of its own.
  ///
  /// Dragging a clip up or down is the same edit either way — it stops being
  /// part of the running order and starts floating over it. Up puts it in
  /// front of whatever else is floating there, down puts it behind.
  Future<void> liftClipToLayer(int index, {required bool above}) async {
    if (index < 0 || index >= clips.length) return;

    final clip = clips[index];
    final path = clip.sourcePath ?? item.path;
    final offset = clipStartTime(index);
    final sourceLength = clip.sourcePath == null ? duration.value : clip.end;

    final layer = EditLayer(
      id: _uuid.v4(),
      sourcePath: path,
      kind: clip.isPhoto ? MediaKind.photo : MediaKind.video,
      role: LayerRole.overlay,
      label:
          clip.label ??
          '${Strings.truncate(item.title, 12)} · '
              '${Formatters.timecode(clip.start)}',
      sourceDuration: sourceLength,
      trimStart: clip.start,
      trimEnd: clip.end,
      // Lands where it was, so it plays over the join it leaves behind.
      offset: offset,
      // Its own audio would double what is underneath it; the Audio panel is
      // where that gets decided.
      volume: 0,
      muted: true,
    );

    if (!clip.isPhoto) {
      final preview = VideoPlayerController.file(File(path));
      try {
        await preview.initialize();
        await preview.setVolume(0);
        await preview.seekTo(clip.start);
        await _primeFrame(preview);
        _layerPlayers[layer.id] = preview;
      } on Exception {
        // The layer still renders on export; only its live preview is gone.
        await preview.dispose();
      }
    }

    _insertLayer(layer, inFront: above);

    // The last block on the track cannot leave it — an empty running order is
    // nothing to render — so it gets copied rather than moved.
    if (clips.length > 1) {
      clips.removeAt(index);
      selectedClipIndex.value = null;
      // The layer holds its own player now, so the track's copy may be idle.
      unawaited(_pruneSources());
      AppNotice.show(above ? 'Lifted in front.' : 'Lifted behind.');
    } else {
      AppNotice.show('Copied to a layer — the last clip stays on the track.');
    }

    selectedLayerId.value = layer.id;
    // Stay on Clips: the layer is in hand and the same verbs still apply to
    // it, so switching panels would take the tools away at the moment they
    // became useful. Its bar is visible in the tracks either way.
    activeLayer.value = ActiveLayer.none;
  }

  /// Overlays paint in list order, so where a layer sits in [layers] is its
  /// z-order: last is in front, first is behind.
  void _insertLayer(EditLayer layer, {required bool inFront}) {
    if (inFront) {
      layers.add(layer);
      return;
    }
    final first = layers.indexWhere((l) => l.role == LayerRole.overlay);
    layers.insert(first < 0 ? layers.length : first, layer);
  }

  // ---- Adding ----

  /// The four `+` buttons around a held clip, and the Add chips that mirror
  /// them: pick a direction, then pick the thing.
  Future<void> addBesideClip(int index, AddSide side) async {
    if (index < 0 || index >= clips.length) return;
    selectedClipIndex.value = index;
    await pauseAll();

    PickMediaSheet.forSide(
      side: side,
      onPick: (picked) => unawaited(_place(picked, index, side)),
    );
  }

  /// Float a clip over the video, where it can be dragged around the canvas.
  ///
  /// The same edit as dragging a clip upward off the track, reached from the
  /// Layers panel — but starting from the library rather than from something
  /// already in the piece, which is the case dragging cannot cover.
  Future<void> addFloatingClip() async {
    await pauseAll();
    PickMediaSheet.show(
      title: 'Float a clip',
      hint:
          'It plays over the video from here, and can be dragged anywhere '
          'on the canvas.',
      onPick: (picked) => unawaited(_float(picked)),
    );
  }

  Future<void> _float(LibraryItem picked) async {
    final layer = await addLayer(picked, role: LayerRole.overlay);
    if (layer == null) return;
    // The thing you just added is the thing you are about to place, so it
    // arrives already in hand with its bounds showing.
    selectedLayerId.value = layer.id;
    AppNotice.show('Drag it anywhere on the video.');
  }

  /// Bring in something to be heard and not seen — a bed, a voiceover.
  Future<void> addSoundBed() async {
    await pauseAll();
    PickMediaSheet.show(
      title: 'Add a sound bed',
      hint:
          'Only its sound is used. It runs under the piece from the start, '
          'at its own level.',
      videoOnly: true,
      onPick: (picked) => unawaited(_addBed(picked)),
    );
  }

  /// A bed taken from a video is stripped to its sound first.
  ///
  /// Otherwise the piece keeps a whole video decoder alive to play a track
  /// nobody can see — on a phone already running one per clip and one per
  /// layer, that is the cheapest decoder in the edit to be rid of. If the
  /// strip fails the video itself is used, because a bed that plays is worth
  /// more than a tidy one that does not.
  Future<void> _addBed(LibraryItem picked) async {
    var source = picked;

    if (picked.kind == MediaKind.video) {
      AppNotice.show('Taking the sound off that clip\u2026');
      final work = Get.find<FileService>().workDir;
      final name = 'bed_${picked.path.hashCode.toUnsigned(32)}.m4a';
      final track = await EncoderService().extractAudio(
        picked.path,
        '${work.path}/$name',
      );

      if (track != null) {
        source = LibraryItem(
          path: track,
          title: picked.title,
          kind: MediaKind.audio,
          sizeBytes: await File(track).length(),
          savedAt: picked.savedAt,
          durationSeconds: picked.durationSeconds,
          source: picked.source,
          sourceMono: picked.sourceMono,
        );
      }
    }

    await addLayer(source, role: LayerRole.audio);
  }

  /// Bring a clip into the split grid rather than over the top of it.
  Future<void> addPanelClip() async {
    await pauseAll();
    PickMediaSheet.show(
      title: 'Add a panel',
      hint:
          'It takes a cell in the split, beside the clip rather than over '
          'it. The canvas grows a cell if it needs one.',
      onPick: (picked) => unawaited(addLayer(picked, role: LayerRole.panel)),
    );
  }

  /// Ask which side first, for the chip that has no edge to be tapped on.
  Future<void> chooseAddSide() async {
    final index = selectedClipIndex.value;
    if (index == null) return;
    await pauseAll();
    AddSideSheet.show(onPick: (side) => unawaited(addBesideClip(index, side)));
  }

  Future<void> _place(LibraryItem picked, int index, AddSide side) async {
    if (!await File(picked.path).exists()) {
      AppNotice.show('That file is no longer on this device.', isError: true);
      return;
    }

    if (!side.isInline) {
      final layer = await addLayer(
        picked,
        role: LayerRole.overlay,
        offset: clipStartTime(index),
        inFront: side == AddSide.above,
      );
      if (layer != null) {
        AppNotice.show(
          side == AddSide.above ? 'Added in front.' : 'Added behind.',
        );
      }
      return;
    }

    final block = await _blockFor(picked);
    if (block == null) return;

    final at = side == AddSide.before ? index : index + 1;
    clips.insert(at, block);
    _showClip(at);
    AppNotice.show(side == AddSide.before ? 'Added before.' : 'Added after.');
  }

  // ---- Layout ----

  /// Whether the timeline and the tool panel are showing.
  ///
  /// Both fold away independently, and the header's focus control folds both
  /// at once — the preview is the thing being judged, and on a phone it only
  /// gets to be full size if everything under it gets out of the way.
  final RxBool timelineOpen = true.obs;
  final RxBool panelOpen = true.obs;

  bool get isFocused => !timelineOpen.value && !panelOpen.value;

  void toggleTimeline() => timelineOpen.value = !timelineOpen.value;
  void togglePanel() => panelOpen.value = !panelOpen.value;

  /// Fold everything away, or bring it all back.
  void toggleFocus() {
    final open = isFocused;
    timelineOpen.value = open;
    panelOpen.value = open;
  }

  /// Turn a library item into a block the running order can hold.
  ///
  /// Opening the file here rather than at the join is the point: a clip that
  /// cannot be played has no business reaching the track, and opening it now
  /// is what lets the preview show it and its frames appear behind it.
  Future<SourceSegment?> _blockFor(LibraryItem picked) async {
    if (!await File(picked.path).exists()) {
      AppNotice.show('That file is no longer on this device.', isError: true);
      return null;
    }

    final isPhoto = picked.kind == MediaKind.photo;
    var length = _stillHold;

    if (!isPhoto) {
      final source = await _openSource(picked.path);
      if (source == null) {
        AppNotice.show('That clip could not be opened.', isError: true);
        return null;
      }
      length = source.value.duration;
    }

    if (length == Duration.zero) {
      AppNotice.show('That clip could not be read.', isError: true);
      return null;
    }

    return SourceSegment(
      start: Duration.zero,
      end: length,
      // A stretch of the file the editor was opened on carries no path at all.
      sourcePath: picked.path == item.path && !isPhoto ? null : picked.path,
      isPhoto: isPhoto,
      label: Strings.truncate(picked.title, 12),
    );
  }

  // ---- The project's clips ----

  /// What this video is made of: chosen once, used as often as you like.
  ///
  /// Gathering the material and arranging it are two different jobs, and doing
  /// them in one pass means reopening the library for every clip. This keeps
  /// the shortlist, so the picking happens once and the building happens after.
  final RxList<LibraryItem> bin = <LibraryItem>[].obs;

  void toggleInBin(LibraryItem picked) {
    final at = bin.indexWhere((i) => i.path == picked.path);
    if (at >= 0) {
      bin.removeAt(at);
    } else {
      // Insertion order is the order they will be laid down in.
      bin.add(picked);
    }
  }

  /// How many times a file is already on the track.
  int usesOf(String path) =>
      clips.where((c) => (c.sourcePath ?? item.path) == path).length;

  Future<void> openProjectClips() async {
    await pauseAll();
    ProjectClipsSheet.show(
      picked: bin,
      usesOf: usesOf,
      onToggle: toggleInBin,
      onAdd: () => unawaited(addBinToTrack()),
      onAddTogether: () => unawaited(addBinTogether()),
    );
  }

  /// Lay every shortlisted clip onto the track, in the order it was picked.
  ///
  /// After the clip in hand when there is one — that is where you were
  /// looking — and on the end otherwise.
  Future<void> addBinToTrack() async {
    final chosen = bin.toList();
    if (chosen.isEmpty) return;

    var at = (selectedClipIndex.value ?? clips.length - 1) + 1;
    var added = 0;

    for (final picked in chosen) {
      final block = await _blockFor(picked);
      if (block == null) continue;
      clips.insert(at.clamp(0, clips.length), block);
      at++;
      added++;
    }

    if (added == 0) {
      AppNotice.show('Nothing could be added.', isError: true);
      return;
    }

    _showClip((at - 1).clamp(0, clips.length - 1));
    AppNotice.show('$added ${added == 1 ? 'clip' : 'clips'} added.');
  }

  /// Bring every shortlisted clip in at once, playing over the piece rather
  /// than after it.
  ///
  /// The track is one thing after another — that is what a running order is —
  /// so clips put on it can never play together however they are arranged.
  /// Playing together means layers, and this is the shortlist read that way:
  /// the grid takes what it can hold and the rest float over it.
  Future<void> addBinTogether() async {
    final chosen = bin.toList();
    if (chosen.isEmpty) return;

    final at = outputPosition.value;
    var added = 0;

    for (final picked in chosen) {
      final role = freePanelSlots > 0 || layout.value == CanvasLayout.single
          ? LayerRole.panel
          : LayerRole.overlay;
      final layer = await addLayer(picked, role: role, offset: at);
      if (layer != null) added++;
    }

    if (added == 0) {
      AppNotice.show('Nothing could be added.', isError: true);
      return;
    }

    tool.value = EditorTool.layers;
    AppNotice.show(
      '$added ${added == 1 ? 'clip plays' : 'clips play'} over this one.',
    );
  }

  // ---- Labels ----

  /// '4 clips · 9:16'
  String get trimLabel {
    final count = clips.length;
    return '$count ${count == 1 ? 'clip' : 'clips'} · $ratio';
  }

  String get selectionLabel {
    final out = Formatters.duration(project.outputDuration);
    final held = selectedClipIndex.value;
    if (held == null) return '$out out';
    return 'clip ${held + 1} · $out out';
  }

  /// '4 clips · 0:38' — what the running order adds up to.
  String get sequenceSummary {
    final count = clips.length;
    return '$count ${count == 1 ? 'clip' : 'clips'} · '
        '${Formatters.timecode(pieceDuration)}';
  }

  // ---- Inspector ----

  /// What the inspector is acting on, and the verbs that belong to it.
  ///
  /// Three subjects, one surface: a clip on the track, a layer over it, or the
  /// piece itself when nothing is held. Keeping them in one place is what
  /// makes a merged video feel like the clip you opened — same header, same
  /// verbs, same level bar, whichever one is in hand.
  ({IconData icon, String title, String subtitle}) get inspectorSubject {
    if (isMoving.value) {
      final move = pendingMove.value;
      return (
        icon: Icons.open_with,
        title: 'moving',
        subtitle:
            'drag it on the video · '
            '${Formatters.duration(moveEnd.value - moveStart.value)} · '
            '${move.style == MoveStyle.glide ? 'glide' : 'jump'}'
            '${move.andBack ? ' and back' : ' and stay'}',
      );
    }

    if (isCutting.value) {
      return (
        icon: Icons.content_cut,
        title: 'cutting',
        subtitle:
            'drag the ends · '
            '${Formatters.duration(cutEnd.value - cutStart.value)} marked',
      );
    }

    final layer = selectedLayer;
    if (layer != null) {
      return (
        icon: switch (layer.role) {
          LayerRole.panel => Icons.dashboard_outlined,
          LayerRole.overlay =>
            layer.kind == MediaKind.photo
                ? Icons.image_outlined
                : Icons.picture_in_picture_alt_outlined,
          LayerRole.audio => Icons.graphic_eq,
        },
        title: _describeLayer(layer),
        subtitle:
            '${Formatters.timecode(layer.offset)} · '
            '${Formatters.duration(layer.trimmedDuration)} · ${layer.label}',
      );
    }

    final held = heldClips;
    if (held.length > 1) {
      final total = held.fold(Duration.zero, (sum, i) => sum + clips[i].length);
      return (
        icon: Icons.library_add_check_outlined,
        title: '${held.length} clips',
        subtitle:
            '${Formatters.duration(total)} · '
            'every tool here sets all of them',
      );
    }

    final index = selectedClipIndex.value;
    if (index != null && index < clips.length) {
      final clip = clips[index];
      return (
        icon: clip.isPhoto ? Icons.image_outlined : Icons.movie_outlined,
        title: multiSelect.value
            ? 'clip ${index + 1} · multi'
            : 'clip ${index + 1}/${clips.length}',
        subtitle:
            '${Formatters.duration(clip.length)} · '
            '${clip.label ?? Strings.truncate(item.title, 18)}',
      );
    }

    return (
      icon: Icons.view_timeline_outlined,
      title: 'the piece',
      subtitle: '$sequenceSummary · $ratio',
    );
  }

  /// Every verb the current selection answers to.
  List<({IconData icon, String label, VoidCallback run, bool danger})>
  get inspectorActions {
    if (isMoving.value) {
      final move = pendingMove.value;
      return [
        (icon: Icons.check, label: 'Done', run: commitMove, danger: false),
        (
          icon: move.style == MoveStyle.glide
              ? Icons.trending_flat
              : Icons.bolt,
          label: move.style == MoveStyle.glide ? 'Glide' : 'Jump',
          run: () => setMoveStyle(
            move.style == MoveStyle.glide ? MoveStyle.jump : MoveStyle.glide,
          ),
          danger: false,
        ),
        (
          icon: move.andBack ? Icons.u_turn_left : Icons.turn_right,
          label: move.andBack ? 'And back' : 'And stay',
          run: () => setMoveReturns(andBack: !move.andBack),
          danger: false,
        ),
        (icon: Icons.close, label: 'Cancel', run: cancelMove, danger: true),
      ];
    }

    // Placing a cut is a mode, and a mode with no way out is a trap.
    if (isCutting.value) {
      return [
        (icon: Icons.check, label: 'Done', run: commitCut, danger: false),
        (icon: Icons.close, label: 'Cancel', run: cancelCut, danger: true),
      ];
    }

    final layer = selectedLayer;
    if (layer != null) {
      return [
        (
          icon: Icons.content_cut,
          label: 'Split',
          run: cutSelectedLayer,
          danger: false,
        ),
        (
          icon: Icons.repeat,
          label: 'Repeat',
          run: repeatSelectedLayer,
          danger: false,
        ),
        (
          icon: Icons.download_outlined,
          label: 'To track',
          run: () => unawaited(dropLayerToTrack()),
          danger: false,
        ),
        (
          icon: Icons.flip_to_front,
          label: 'Front',
          run: () => restackSelectedLayer(forward: true),
          danger: false,
        ),
        (
          icon: Icons.flip_to_back,
          label: 'Back',
          run: () => restackSelectedLayer(forward: false),
          danger: false,
        ),
        if (layer.role == LayerRole.overlay)
          (
            icon: layer.fill ? Icons.crop_free : Icons.fit_screen_outlined,
            label: layer.fill ? 'Fill' : 'Fit',
            run: () => toggleLayerFill(layer.id),
            danger: false,
          ),
        (
          icon: layer.muted ? Icons.volume_off : Icons.volume_up,
          label: layer.muted ? 'Unmute' : 'Mute',
          run: () => unawaited(setSelectedAudio(isMuted: !layer.muted)),
          danger: false,
        ),
        (
          icon: isSoloed ? Icons.headset : Icons.headset_outlined,
          label: isSoloed ? 'Unsolo' : 'Solo',
          run: () => unawaited(toggleSolo()),
          danger: false,
        ),
        if (layer.role == LayerRole.overlay) ...[
          (
            icon: Icons.open_with,
            label: 'Move',
            run: () => unawaited(beginMove()),
            danger: false,
          ),
          if (layer.moves.isNotEmpty)
            (
              icon: Icons.settings_backup_restore,
              label: 'Unmove',
              run: undoLastMove,
              danger: false,
            ),
        ],
        (
          icon: Icons.delete_outline,
          label: 'Remove',
          run: () => deleteLayer(layer.id),
          danger: true,
        ),
      ];
    }

    // Several in hand: only the verbs that mean something for a set.
    final held = heldClips;
    if (held.length > 1) {
      return [
        (icon: Icons.call_merge, label: 'Join', run: joinMarked, danger: false),
        (
          icon: Icons.north,
          label: 'Lift all',
          run: () => unawaited(_liftMarked()),
          danger: false,
        ),
        (
          icon: Icons.done_all,
          label: 'Multi',
          run: toggleMultiSelect,
          danger: false,
        ),
        (
          icon: Icons.delete_outline,
          label: 'Remove',
          run: deleteMarked,
          danger: true,
        ),
      ];
    }

    final index = selectedClipIndex.value;
    if (index != null && index < clips.length) {
      final clip = clips[index];
      return [
        (
          icon: Icons.content_cut,
          label: 'Split',
          run: splitAtPlayhead,
          danger: false,
        ),
        (
          icon: multiSelect.value
              ? Icons.done_all
              : Icons.check_box_outline_blank,
          label: multiSelect.value ? 'Multi on' : 'Multi',
          run: toggleMultiSelect,
          danger: false,
        ),
        (
          icon: Icons.straighten,
          label: 'Cut out',
          run: () => unawaited(beginCut()),
          danger: false,
        ),
        (
          icon: Icons.repeat,
          label: 'Repeat',
          run: repeatSelectedClip,
          danger: false,
        ),
        (
          icon: Icons.west,
          label: 'Back',
          run: () => nudgeSelectedClip(-1),
          danger: false,
        ),
        (
          icon: Icons.east,
          label: 'On',
          run: () => nudgeSelectedClip(1),
          danger: false,
        ),
        (
          icon: Icons.north,
          label: 'Lift',
          run: () => unawaited(liftClipToLayer(index, above: true)),
          danger: false,
        ),
        (
          icon: Icons.south,
          label: 'Tuck',
          run: () => unawaited(liftClipToLayer(index, above: false)),
          danger: false,
        ),
        (
          icon: Icons.add,
          label: 'Before',
          run: () => unawaited(addBesideClip(index, AddSide.before)),
          danger: false,
        ),
        (
          icon: Icons.add,
          label: 'After',
          run: () => unawaited(addBesideClip(index, AddSide.after)),
          danger: false,
        ),
        (
          icon: Icons.video_library_outlined,
          label: 'Clips',
          run: () => unawaited(openProjectClips()),
          danger: false,
        ),
        (
          icon: Icons.layers_outlined,
          label: 'On top',
          run: () => unawaited(addBesideClip(index, AddSide.above)),
          danger: false,
        ),
        (
          icon: Icons.layers_clear_outlined,
          label: 'Behind',
          run: () => unawaited(addBesideClip(index, AddSide.behind)),
          danger: false,
        ),
        (
          icon: clip.volume == 0 ? Icons.volume_off : Icons.volume_up,
          label: clip.volume == 0 ? 'Unmute' : 'Mute',
          run: () => unawaited(setSelectedAudio(isMuted: clip.volume != 0)),
          danger: false,
        ),
        (
          icon: Icons.delete_outline,
          label: 'Remove',
          run: deleteSelectedClip,
          danger: true,
        ),
      ];
    }

    return [
      (
        icon: Icons.content_cut,
        label: 'Split',
        run: splitAtPlayhead,
        danger: false,
      ),
      (
        icon: Icons.video_library_outlined,
        label: 'Clips',
        run: () => unawaited(openProjectClips()),
        danger: false,
      ),
      (
        icon: multiSelect.value
            ? Icons.done_all
            : Icons.check_box_outline_blank,
        label: multiSelect.value ? 'Multi on' : 'Multi',
        run: toggleMultiSelect,
        danger: false,
      ),
      (
        icon: Icons.picture_in_picture_alt_outlined,
        label: 'Float',
        run: () => unawaited(addFloatingClip()),
        danger: false,
      ),
      (
        icon: Icons.graphic_eq,
        label: 'Sound',
        run: () => unawaited(addSoundBed()),
        danger: false,
      ),
      (
        icon: Icons.videocam_outlined,
        label: 'Record',
        run: () => unawaited(recordCamera()),
        danger: false,
      ),
      (
        icon: Icons.fast_rewind,
        label: 'Reverse',
        run: () => reversed.value = !reversed.value,
        danger: false,
      ),
      (icon: Icons.restart_alt, label: 'Reset', run: resetClips, danger: true),
    ];
  }

  /// The overlay in hand, if it is one that can be resized on the canvas.
  ///
  /// While a move is being placed this is the size it is moving *to*, so the
  /// same bar that sets a layer's size sets what it grows or shrinks into.
  double? get inspectorScale {
    if (isMoving.value) return pendingMove.value.scale;
    final layer = selectedLayer;
    if (layer == null || layer.role != LayerRole.overlay) return null;
    return layer.scale;
  }

  void setInspectorScale(double value) {
    if (isMoving.value) {
      setMoveScale(value);
      return;
    }
    setLayerScale(selectedLayerId.value ?? '', value);
  }

  // ---- Tool panel ----

  List<EditorPanel> get panels => kEditorPanels;

  EditorPanel get panel => panelFor(tool.value);

  /// Options for whichever tool is open.
  ///
  /// Clips has none: it is the inspector, which states its subject and lays
  /// its verbs out as icons. Everything else is a short list of words.
  List<String> get currentChips {
    // Framing belongs to a clip; the canvas belongs to the export. Which of
    // the two the Canvas panel offers depends on whether anything is held.
    if (tool.value == EditorTool.ratio && hasSelection) {
      return const ['Fill', 'Fit whole'];
    }
    return panel.chips;
  }

  String _describeLayer(EditLayer layer) => switch (layer.role) {
    LayerRole.panel => 'panel',
    LayerRole.overlay => layer.isCamera ? 'camera' : 'floating',
    LayerRole.audio => 'sound',
  };

  void setTool(EditorTool value) {
    tool.value = value;
    // Opening a layer's panel selects that layer, so the size chips and the
    // drag marks always refer to the thing you are looking at.
    switch (value) {
      case EditorTool.text:
        overlayField.text = overlayText.value ?? '';
        activeLayer.value = ActiveLayer.text;
      case EditorTool.image:
        activeLayer.value = ActiveLayer.image;
      case EditorTool.layers:
      case EditorTool.audio:
        // Both act on a selected source, so the decoration marks step aside
        // without disturbing which layer is picked.
        activeLayer.value = ActiveLayer.none;
      default:
        activeLayer.value = ActiveLayer.none;
    }
  }

  void selectLayer(ActiveLayer layer) => activeLayer.value = layer;

  void moveText(double x, double y) {
    textX.value = x;
    textY.value = y;
  }

  void moveImage(double x, double y) {
    imageX.value = x;
    imageY.value = y;
  }

  /// Pick something from the camera roll to lay over the video.
  Future<void> pickImage() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
      );
      if (picked == null) return;
      overlayImagePath.value = picked.path;
      activeLayer.value = ActiveLayer.image;
    } on Exception catch (e) {
      AppNotice.show(
        ErrorText.humanize(e, fallback: 'Could not open that image.'),
        isError: true,
      );
    }
  }

  /// Which chip reads as active for the open panel.
  String? get activeChip => switch (tool.value) {
    EditorTool.trim => null,
    EditorTool.text => (overlayText.value?.isEmpty ?? true) ? 'Clear' : null,
    EditorTool.image =>
      (overlayImagePath.value?.isEmpty ?? true) ? 'Add' : null,
    // The Layers panel is a layout picker and a list, not chips.
    EditorTool.layers => null,
    EditorTool.audio =>
      selectedMuted
          ? 'Mute'
          : selectedVolume == 1
          ? 'Original'
          : null,
    EditorTool.look => selectedLook,
    EditorTool.speed => switch (speed.value) {
      0.5 => '0.5×',
      1.5 => '1.5×',
      2.0 => '2×',
      _ => '1×',
    },
    EditorTool.ratio =>
      hasSelection ? (selectedLetterbox ? 'Fit whole' : 'Fill') : ratio,
  };

  /// Every chip does something to the project.
  Future<void> tapChip(String chip) async {
    switch (tool.value) {
      case EditorTool.trim:
        // Handled by the inspector, which has its own verbs.
        break;

      case EditorTool.text:
        switch (chip) {
          case 'Use title':
            overlayText.value = Strings.safeTitle(
              item.title.toUpperCase(),
              max: 80,
            );
            overlayField.text = overlayText.value!;
            activeLayer.value = ActiveLayer.text;
          default:
            overlayText.value = null;
            overlayField.clear();
            textScale.value = 1;
            textX.value = 0.5;
            textY.value = 0.5;
        }

      case EditorTool.image:
        switch (chip) {
          case 'Add':
            await pickImage();
          default:
            overlayImagePath.value = null;
            imageScale.value = 0.35;
            imageX.value = 0.5;
            imageY.value = 0.28;
        }

      case EditorTool.layers:
        // Handled by the Layers panel's own controls.
        break;

      case EditorTool.audio:
        // Rides the level of whichever source is selected, so a music bed can
        // sit under dialogue instead of fighting it. The bar does the setting;
        // these two are the readings worth reaching in one tap.
        switch (chip) {
          case 'Mute':
            await setSelectedAudio(isMuted: true);
          default:
            await setSelectedAudio(isMuted: false, level: 1);
        }

      case EditorTool.look:
        setSelectedLook(chip);

      case EditorTool.speed:
        speed.value = switch (chip) {
          '0.5×' => 0.5,
          '1.5×' => 1.5,
          '2×' => 2.0,
          _ => 1.0,
        };
        for (final controller in _sources.values) {
          await controller.setPlaybackSpeed(speed.value);
        }

      case EditorTool.ratio:
        // With something in hand the chips are that clip's framing; with
        // nothing in hand they are the canvas, which is the whole export.
        switch (chip) {
          case 'Fill':
            setSelectedFraming(letterbox: false);
          case 'Fit whole':
            setSelectedFraming(letterbox: true);
          default:
            _session.setRatio(chip);
        }
    }
  }

  final RxBool reversed = false.obs;

  void setTextScale(double value) => textScale.value = value.clamp(0.4, 4.0);

  void setImageScale(double value) => imageScale.value = value.clamp(0.05, 1.0);

  void setOverlayText(String value) {
    overlayText.value = value.trim().isEmpty ? null : value;
    if (overlayText.value != null) activeLayer.value = ActiveLayer.text;
  }

  // ---- Layer management ----

  List<EditLayer> get panelLayers =>
      layers.where((l) => l.role == LayerRole.panel).toList();

  List<EditLayer> get overlayLayers =>
      layers.where((l) => l.role == LayerRole.overlay).toList();

  List<EditLayer> get audioLayers =>
      layers.where((l) => l.role == LayerRole.audio).toList();

  VideoPlayerController? playerFor(String layerId) => _layerPlayers[layerId];

  /// Frames for a layer's bar. A picture is its own thumbnail; a video shows
  /// the stretch of its filmstrip that the layer's trim actually covers.
  List<String> framesForLayer(EditLayer layer) {
    if (layer.kind == MediaKind.photo) return [layer.sourcePath];

    final strip = stripFor(layer.sourcePath);
    final source = layer.sourceDuration.inMilliseconds;
    if (strip.isEmpty || source <= 0) return const [];

    final first = (layer.trimStart.inMilliseconds / source * strip.length)
        .floor()
        .clamp(0, strip.length - 1);
    final last = (layer.trimEnd.inMilliseconds / source * strip.length)
        .ceil()
        .clamp(first + 1, strip.length);
    return strip.sublist(first, last);
  }

  /// Whether the playhead currently sits inside this layer's window.
  ///
  /// A layer is placed against the finished piece, not against the source
  /// file, so this is asked in output time — the same clock its bar is drawn
  /// on.
  bool isLayerLive(EditLayer layer) =>
      outputPosition.value >= layer.offset && outputPosition.value < layer.end;

  EditLayer? get selectedLayer {
    final id = selectedLayerId.value;
    if (id == null) return null;
    return layers.firstWhereOrNull((l) => l.id == id);
  }

  /// How many more panels the current layout can hold.
  int get freePanelSlots =>
      (layout.value.panelCount - 1 - panelLayers.length).clamp(0, 3);

  /// The whole piece, running order or a late-starting layer, whichever
  /// runs longer.
  Duration get timelineDuration {
    var longest = pieceDuration;
    for (final layer in layers) {
      if (layer.end > longest) longest = layer.end;
    }
    return longest.isNegative ? Duration.zero : longest;
  }

  /// Bring a saved item in as a new layer.
  ///
  /// A panel joins the grid — and if the canvas is still full-frame, the grid
  /// grows to hold it, because asking someone to pick a layout before they
  /// have anything to put in it is backwards.
  Future<EditLayer?> addLayer(
    LibraryItem item, {
    required LayerRole role,
    bool isCamera = false,
    Duration? offset,
    bool inFront = true,
  }) async {
    if (role == LayerRole.panel && freePanelSlots <= 0) {
      layout.value = switch (layout.value) {
        CanvasLayout.single => CanvasLayout.sideBySide,
        CanvasLayout.sideBySide ||
        CanvasLayout.stacked => CanvasLayout.triptych,
        _ => CanvasLayout.quad,
      };
    }

    // A picture has no runtime of its own, so it is held for as long as a
    // still anywhere else in the piece is. Its bar can then be dragged and
    // trimmed like any other.
    var sourceDuration = item.kind == MediaKind.photo
        ? _stillHold
        : (item.duration ?? Duration.zero);
    VideoPlayerController? player;

    if (item.kind != MediaKind.photo) {
      final file = File(item.path);
      if (!await file.exists()) {
        AppNotice.show('That file is no longer on this device.', isError: true);
        return null;
      }
      player = VideoPlayerController.file(file);
      try {
        await player.initialize();
        sourceDuration = player.value.duration;
        await player.setLooping(false);
        // A new layer starts silent under the base clip rather than shouting
        // over it; the Audio panel is where that gets decided.
        await player.setVolume(role == LayerRole.audio ? 1 : 0);
        await player.seekTo(Duration.zero);
        // A bed has no picture to prime, and priming one would be audible.
        if (role != LayerRole.audio) await _primeFrame(player);
        // Its bar carries frames like any other clip, which is how you tell
        // four layers apart at a glance.
        unawaited(_loadFilmstrip(item.path, sourceDuration));
      } on Exception {
        await player.dispose();
        AppNotice.show('That file could not be opened.', isError: true);
        return null;
      }
    }

    final layer = EditLayer(
      id: _uuid.v4(),
      sourcePath: item.path,
      kind: item.kind,
      role: role,
      label: item.title,
      sourceDuration: sourceDuration,
      // Dropped where it was asked for, or at the playhead — which is
      // where you were looking.
      offset: role == LayerRole.audio
          ? Duration.zero
          : (offset ?? outputPosition.value),
      volume: role == LayerRole.audio ? 0.6 : 1.0,
      isCamera: isCamera,
    );

    if (player != null) _layerPlayers[layer.id] = player;
    _insertLayer(layer, inFront: inFront);
    selectedLayerId.value = layer.id;

    // Every player is opened silent so it cannot blurt over the piece while
    // it is being set up. Without this the layer then *stayed* silent until
    // something unrelated recomputed the mix — a clip that plainly played
    // but could not be heard.
    await _applyMix();
    // And it has to be running by the time the picture is, not a beat later.
    await _resyncLayers();
    return layer;
  }

  /// Record a clip and float it over the edit.
  ///
  /// A camera clip arrives as an overlay rather than a panel because the
  /// reaction-cam shape is what it is almost always for — and it can be moved
  /// into the grid from the Layers panel if not.
  Future<void> recordCamera() async {
    await pauseAll();
    final result = await Get.toNamed<dynamic>(AppRoutes.camera);
    if (result is! LibraryItem) return;
    await addLayer(result, role: LayerRole.overlay, isCamera: true);
  }

  Future<void> removeLayer(String id) async {
    final player = _layerPlayers.remove(id);
    await player?.dispose();
    layers.removeWhere((l) => l.id == id);
    if (selectedLayerId.value == id) selectedLayerId.value = null;
    if (soloLayerId.value == id) {
      // The layer everything was silenced for is gone; give the mix back.
      soloLayerId.value = null;
      scope.value = PlayScope.all;
    }
    await _applyMix();
  }

  /// Distinct from [selectLayer], which picks the text or image decoration.
  /// This picks a *source* — a panel, a picture-in-picture, an audio bed.
  ///
  /// One thing in hand at a time: picking a layer up puts down whatever clip
  /// was held on the track, so the Clips panel is never acting on two things
  /// at once.
  void selectEditLayer(String? id) {
    selectedLayerId.value = id;
    if (id != null) {
      selectedClipIndex.value = null;
      isCutting.value = false;
    }
  }

  // ---- Moving a layer about ----

  /// True while a move is being marked out on the timeline.
  final RxBool isMoving = false.obs;

  /// The move being placed, in output time, and where it is going.
  final Rx<Duration> moveStart = Duration.zero.obs;
  final Rx<Duration> moveEnd = Duration.zero.obs;
  final Rx<LayerMove> pendingMove = const LayerMove(
    start: Duration.zero,
    end: Duration.zero,
    x: 0.5,
    y: 0.5,
    scale: 0.34,
  ).obs;

  /// Where a layer sits at the playhead, once its moves have had their say.
  ///
  /// While one is being placed the pending move counts too, so dragging the
  /// clip around the canvas is dragging it to where it will go.
  ({double x, double y, double scale}) placementOf(EditLayer layer) {
    final live = <LayerMove>[
      ...layer.moves,
      if (isMoving.value && selectedLayerId.value == layer.id)
        pendingMove.value.copyWith(start: moveStart.value, end: moveEnd.value),
    ];
    return resolvePlacement(
      at: outputPosition.value,
      moves: live,
      x: layer.x,
      y: layer.y,
      scale: layer.scale,
    );
  }

  /// Start marking out a move over the held layer.
  ///
  /// It opens across the middle of the layer's own window because that is
  /// where a move almost always wants to be — a layer that moves the instant
  /// it appears reads as a mistake rather than as a move.
  Future<void> beginMove() async {
    final layer = selectedLayer;
    if (layer == null || layer.role != LayerRole.overlay) {
      AppNotice.show('Hold a floating clip to move it.', isError: true);
      return;
    }
    if (layer.moves.length >= _maxMoves) {
      AppNotice.show(
        'That layer already has all the moves it can hold.',
        isError: true,
      );
      return;
    }

    await pauseAll();

    final span = layer.trimmedDuration;
    final quarter = Duration(microseconds: span.inMicroseconds ~/ 4);
    moveStart.value = layer.offset + quarter;
    moveEnd.value = layer.end - quarter;

    // It starts where the layer already is, so the first thing you do is put
    // it somewhere — rather than undoing a jump you did not ask for.
    pendingMove.value = LayerMove(
      start: moveStart.value,
      end: moveEnd.value,
      x: layer.x,
      y: layer.y,
      scale: layer.scale,
    );

    isMoving.value = true;
    unawaited(seekOutput(moveEnd.value));
  }

  /// Both ends stay inside the layer's own window: a move outside the time
  /// the layer is on screen is a move nobody can see.
  void dragMoveStart(double fraction) {
    final layer = selectedLayer;
    if (layer == null) return;

    var target = playDuration * fraction.clamp(0, 1);
    final lower = layer.offset;
    var upper = moveEnd.value - _minSelection;
    if (upper < lower) upper = lower;
    if (target < lower) target = lower;
    if (target > upper) target = upper;

    moveStart.value = target;
    unawaited(seekOutput(target));
  }

  void dragMoveEnd(double fraction) {
    final layer = selectedLayer;
    if (layer == null) return;

    var target = playDuration * fraction.clamp(0, 1);
    final ceiling = layer.end;
    var floor = moveStart.value + _minSelection;
    if (floor > ceiling) floor = ceiling;
    if (target > ceiling) target = ceiling;
    if (target < floor) target = floor;

    moveEnd.value = target;
    unawaited(seekOutput(target));
  }

  void setMoveStyle(MoveStyle style) =>
      pendingMove.value = pendingMove.value.copyWith(style: style);

  void setMoveReturns({required bool andBack}) =>
      pendingMove.value = pendingMove.value.copyWith(andBack: andBack);

  void setMoveScale(double value) => pendingMove.value = pendingMove.value
      .copyWith(scale: value.clamp(0.1, 1.0));

  void commitMove() {
    final layer = selectedLayer;
    isMoving.value = false;
    if (layer == null) return;

    final move = pendingMove.value.copyWith(
      start: moveStart.value,
      end: moveEnd.value,
    );
    if (move.isEmpty) return;

    _replace(layer.copyWith(moves: [...layer.moves, move]));
    AppNotice.show(move.andBack ? 'Moves and comes back.' : 'Moves and stays.');
  }

  void cancelMove() => isMoving.value = false;

  /// Take the last move off the held layer.
  void undoLastMove() {
    final layer = selectedLayer;
    if (layer == null || layer.moves.isEmpty) return;
    _replace(
      layer.copyWith(moves: layer.moves.sublist(0, layer.moves.length - 1)),
    );
    AppNotice.show('Move removed.');
  }

  /// The most moves one layer will carry. Each one doubles the length of the
  /// expression the encoder writes, and four is more choreography than
  /// anything on a phone needs.
  static const int _maxMoves = 4;

  // ---- Editing a layer ----

  /// Cut the held layer in two, at the playhead.
  ///
  /// A layer is a piece of film like any other and gets the same edits — but
  /// it is placed against the piece rather than laid out along it, so there is
  /// no room on its bar for the two handles the track's cut uses. The playhead
  /// is the split, which is one gesture rather than three and is exactly as
  /// precise, because a tap already puts the playhead anywhere.
  void cutSelectedLayer() {
    final layer = selectedLayer;
    if (layer == null) return;

    final at = outputPosition.value;
    final into = at - layer.offset;
    if (into <= _minGrain || into >= layer.trimmedDuration - _minGrain) {
      AppNotice.show(
        'Put the playhead inside this layer to cut it.',
        isError: true,
      );
      return;
    }

    final index = layers.indexWhere((l) => l.id == layer.id);
    if (index < 0) return;

    final head = layer.copyWith(trimEnd: layer.trimStart + into);
    final tail = EditLayer(
      id: _uuid.v4(),
      sourcePath: layer.sourcePath,
      kind: layer.kind,
      role: layer.role,
      label: layer.label,
      sourceDuration: layer.sourceDuration,
      offset: at,
      trimStart: layer.trimStart + into,
      trimEnd: layer.trimEnd,
      x: layer.x,
      y: layer.y,
      scale: layer.scale,
      muted: layer.muted,
      volume: layer.volume,
      isCamera: layer.isCamera,
      fill: layer.fill,
    );

    layers[index] = head;
    layers.insert(index + 1, tail);
    unawaited(_openLayerPlayer(tail));
    selectedLayerId.value = tail.id;
    AppNotice.show('Layer cut in two.');
  }

  /// Play the held layer again, straight after itself.
  void repeatSelectedLayer() {
    final layer = selectedLayer;
    if (layer == null) return;

    final index = layers.indexWhere((l) => l.id == layer.id);
    if (index < 0) return;

    final copy = EditLayer(
      id: _uuid.v4(),
      sourcePath: layer.sourcePath,
      kind: layer.kind,
      role: layer.role,
      label: layer.label,
      sourceDuration: layer.sourceDuration,
      offset: layer.end,
      trimStart: layer.trimStart,
      trimEnd: layer.trimEnd,
      x: layer.x,
      y: layer.y,
      scale: layer.scale,
      muted: layer.muted,
      volume: layer.volume,
      isCamera: layer.isCamera,
      fill: layer.fill,
    );

    layers.insert(index + 1, copy);
    unawaited(_openLayerPlayer(copy));
    selectedLayerId.value = copy.id;
    AppNotice.show('Repeated.');
  }

  /// Move the held layer through the stack — what paints over what.
  void restackSelectedLayer({required bool forward}) {
    final layer = selectedLayer;
    if (layer == null) return;

    final index = layers.indexWhere((l) => l.id == layer.id);
    final target = index + (forward ? 1 : -1);
    if (index < 0 || target < 0 || target >= layers.length) return;

    layers.removeAt(index);
    layers.insert(target, layer);
    AppNotice.show(forward ? 'Moved in front.' : 'Moved behind.');
  }

  /// Put the held layer back into the running order, as its own clip.
  ///
  /// The other half of dragging a clip up off the track. Without it a lift is
  /// a one-way door, and the only way back is to delete the layer and cut the
  /// clip out again.
  Future<void> dropLayerToTrack() async {
    final layer = selectedLayer;
    if (layer == null) return;
    if (layer.role == LayerRole.audio) {
      AppNotice.show('A sound bed has no picture to place.', isError: true);
      return;
    }

    if (layer.kind != MediaKind.photo &&
        await _openSource(layer.sourcePath) == null) {
      AppNotice.show('That layer could not be opened.', isError: true);
      return;
    }

    final at = clipAtOutput(layer.offset) ?? clips.length - 1;
    clips.insert(
      at + 1,
      SourceSegment(
        start: layer.trimStart,
        end: layer.trimEnd,
        sourcePath: layer.sourcePath == item.path ? null : layer.sourcePath,
        isPhoto: layer.kind == MediaKind.photo,
        label: Strings.truncate(layer.label, 12),
      ),
    );

    await removeLayer(layer.id);
    _showClip(at + 1);
    AppNotice.show('Dropped onto the track.');
  }

  /// A cut or a repeat makes a second layer over the same file; it needs its
  /// own player or the preview shows one of them and not the other.
  Future<void> _openLayerPlayer(EditLayer layer) async {
    if (layer.kind == MediaKind.photo) return;

    final preview = VideoPlayerController.file(File(layer.sourcePath));
    try {
      await preview.initialize();
      await preview.setLooping(false);
      await preview.setVolume(layer.muted ? 0 : layer.volume.clamp(0, 1));
      await preview.seekTo(layer.trimStart);
      await _primeFrame(preview);
      _layerPlayers[layer.id] = preview;
    } on Exception {
      // It still renders on export; only its live preview is missing.
      await preview.dispose();
    }
  }

  void setLayout(CanvasLayout value) {
    layout.value = value;
    // Shrinking the grid pushes the panels that no longer fit into floating
    // overlays rather than silently dropping someone's clip.
    final allowed = value.panelCount - 1;
    final panels = panelLayers;
    for (var i = allowed; i < panels.length; i++) {
      _replace(panels[i].copyWith(role: LayerRole.overlay));
    }
  }

  void _replace(EditLayer layer) {
    final index = layers.indexWhere((l) => l.id == layer.id);
    if (index >= 0) layers[index] = layer;
  }

  /// Slide a layer along the timeline. [deltaFraction] is of the whole piece.
  void nudgeLayer(String id, double deltaFraction) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    final total = timelineDuration.inMilliseconds;
    if (total <= 0) return;

    final shifted = layer.offset.inMilliseconds + (deltaFraction * total);
    _replace(
      layer.copyWith(
        offset: Duration(milliseconds: shifted.clamp(0, total).round()),
      ),
    );
  }

  void moveLayerOverlay(String id, double x, double y) {
    // While a move is being placed, dragging it about the canvas is choosing
    // where it goes rather than moving it outright — which is the only way to
    // pick a destination without a second set of controls for doing so.
    if (isMoving.value && selectedLayerId.value == id) {
      pendingMove.value = pendingMove.value.copyWith(x: x, y: y);
      return;
    }

    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    _replace(layer.copyWith(x: x, y: y));
  }

  /// Set an overlay's size directly, from the size bar.
  void setLayerScale(String id, double scale) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    _replace(layer.copyWith(scale: scale.clamp(0.1, 1.0)));
  }

  void toggleLayerFill(String id) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    _replace(layer.copyWith(fill: !layer.fill));
  }

  /// Trim an added layer, in its own source time.
  ///
  /// [fraction] is across that layer's own source, not the master timeline —
  /// its bar is the ruler, which is what makes dragging its ends feel like
  /// trimming the clip rather than moving it.
  void dragLayerTrimStart(String id, double fraction) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    final target = layer.sourceDuration * fraction.clamp(0, 1);
    final limit = layer.trimEnd - _minSelection;
    _replace(layer.copyWith(trimStart: target > limit ? limit : target));
  }

  void dragLayerTrimEnd(String id, double fraction) {
    final layer = layers.firstWhereOrNull((l) => l.id == id);
    if (layer == null) return;
    final target = layer.sourceDuration * fraction.clamp(0, 1);
    final floor = layer.trimStart + _minSelection;
    var end = target < floor ? floor : target;
    if (end > layer.sourceDuration) end = layer.sourceDuration;
    _replace(layer.copyWith(trimEnd: end));
  }

  // ---- Per-layer audio ----

  /// The level of whichever source is in hand: the layer, then the clip on
  /// the track, then the piece itself — so the Audio panel always has
  /// something to act on, and it is always the thing you just selected.
  bool get selectedMuted {
    final layer = selectedLayer;
    if (layer != null) return layer.muted;
    final clip = selectedClip;
    if (clip != null) return clip.volume == 0;
    return muted.value;
  }

  double get selectedVolume =>
      selectedLayer?.volume ?? selectedClip?.volume ?? volume.value;

  String get selectedLabel {
    final layer = selectedLayer;
    if (layer != null) return layer.label;
    final index = selectedClipIndex.value;
    if (index == null) return 'the whole piece';
    return clips[index].label ?? 'clip ${index + 1}';
  }

  /// A clip's own level times the piece's, which is what you actually hear.
  ///
  /// The platform player caps at 1, so a boost past that shows in the reading
  /// and lands in the export without being audible in the preview.
  double _levelFor(SourceSegment block) =>
      muted.value ? 0 : (volume.value * block.volume).clamp(0.0, 1.0);

  /// Set every player's level from the state, in one pass.
  ///
  /// Levels are derived rather than nudged: solo, mute, the piece's level and
  /// a block's own all interact, and a mix that is patched at each of those
  /// call sites is a mix that eventually gets stuck silent.
  Future<void> _applyMix() async {
    final solo = soloLayerId.value;

    final block = _cursorClip;
    if (block != null) {
      await _sources[_pathOf(block)]?.setVolume(
        solo == null ? _levelFor(block) : 0,
      );
    }

    for (final layer in layers) {
      final player = _layerPlayers[layer.id];
      if (player == null) continue;
      final silent = layer.muted || (solo != null && layer.id != solo);
      await player.setVolume(silent ? 0 : layer.volume.clamp(0.0, 1.0));
    }
  }

  /// The grade on whatever is in hand — the piece's when nothing is.
  String get selectedLook =>
      selectedLayer?.look ?? selectedClip?.look ?? look.value;

  /// Grade whatever is in hand.
  ///
  /// The whole point of holding something is that the tools then act on it.
  /// A grade set with nothing selected is the piece's, and every block that
  /// has not been graded on its own follows it.
  void setSelectedLook(String value) {
    final layer = selectedLayer;
    if (layer != null) {
      _replace(layer.withLook(value));
      return;
    }

    final held = heldClips;
    if (held.isNotEmpty) {
      for (final index in held) {
        clips[index] = clips[index].withLook(value);
      }
      return;
    }

    look.value = value;
  }

  /// Whether the block in hand keeps its own shape inside the canvas.
  bool get selectedLetterbox => selectedLayer != null
      ? !selectedLayer!.fill
      : (selectedClip?.letterbox ?? false);

  /// Fill the canvas and crop the overhang, or fit the whole frame and
  /// letterbox it.
  ///
  /// The nearest thing to a per-clip aspect ratio there is: one export has one
  /// canvas, so a clip shot in another shape either loses its edges or keeps
  /// them with bars. Which of those is right is a decision per clip.
  void setSelectedFraming({required bool letterbox}) {
    final layer = selectedLayer;
    if (layer != null) {
      _replace(layer.copyWith(fill: !letterbox));
      return;
    }

    final held = heldClips;
    if (held.isEmpty) {
      AppNotice.show(
        'Hold a clip first — framing is set per clip.',
        isError: true,
      );
      return;
    }
    for (final index in held) {
      clips[index] = clips[index].copyWith(letterbox: letterbox);
    }
  }

  /// The grade the preview should show for the base track: whatever block the
  /// playhead is over, falling back to the piece's.
  String get activeLook => _cursorClip?.look ?? look.value;

  Future<void> setSelectedAudio({bool? isMuted, double? level}) async {
    final layer = selectedLayer;
    if (layer != null) {
      final updated = layer.copyWith(
        muted: isMuted ?? layer.muted,
        volume: level ?? layer.volume,
      );
      _replace(updated);
      await _applyMix();
      return;
    }

    final held = heldClips;
    if (held.isNotEmpty) {
      for (final index in held) {
        final clip = clips[index];
        // Muting is a level of nothing; coming back off mute lands at as
        // recorded, because there is no other level it could mean.
        final next = isMuted == true
            ? 0.0
            : (level ?? (clip.volume == 0 ? 1.0 : clip.volume));
        clips[index] = clip.copyWith(volume: next);
      }
      await _applyMix();
      return;
    }

    if (isMuted != null) muted.value = isMuted;
    if (level != null) volume.value = level;
    await _applyMix();
  }

  /// Keep every layer's playhead lined up with the master one.
  Future<void> _syncLayers(Duration master) async {
    if (_syncing) return;
    _syncing = true;
    try {
      await _syncLayersNow(master);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncLayersNow(Duration master) async {
    for (final layer in layers) {
      final player = _layerPlayers[layer.id];
      if (player == null || !player.value.isInitialized) continue;

      final live = master >= layer.offset && master < layer.end;
      if (!live) {
        if (player.value.isPlaying) await player.pause();
        continue;
      }

      final want = layer.trimStart + (master - layer.offset);
      // Only correct real drift — seeking every frame would stutter. But a
      // player parked at the end of its own file is a special case: calling
      // play() there does nothing at all, so it has to be sent back first or
      // the layer never starts again.
      final parked = player.value.position >= layer.trimEnd;
      if (parked ||
          (player.value.position - want).abs() >
              const Duration(milliseconds: 320)) {
        await player.seekTo(want);
      }
      if (playing.value && !player.value.isPlaying) {
        await player.play();
      } else if (!playing.value && player.value.isPlaying) {
        await player.pause();
      }
    }
  }

  // ---- Export ----

  /// The single object the encoder renders.
  EditProject get project => EditProject(
    sourcePath: item.path,
    duration: duration.value,
    // The running order is the whole truth now; the trim is left wide open so
    // an untouched clip still reads as untouched and exports as a copy.
    trimStart: Duration.zero,
    trimEnd: duration.value,
    ratio: ratio,
    speed: speed.value,
    muted: muted.value,
    volume: volume.value,
    overlayText: overlayText.value,
    textX: textX.value,
    textY: textY.value,
    textScale: textScale.value,
    overlayImagePath: overlayImagePath.value,
    imageX: imageX.value,
    imageY: imageY.value,
    imageScale: imageScale.value,
    look: look.value,
    reversed: reversed.value,
    layers: layers.toList(),
    layout: layout.value,
    sequence: clips.toList(),
  );

  Future<void> pauseForSheet() async {
    await pauseAll();
  }

  /// Watch the piece end to end before committing to a render.
  Future<void> openReview() async {
    await pauseAll();
    playing.value = false;
    await Get.toNamed<void>(AppRoutes.review);
  }

  @override
  void onClose() {
    _stopTail();
    _stopLayerClock();
    // Leaving is the one moment the edit definitely has to be on disk, so it
    // is written straight out rather than waiting on the debounce.
    _saveSoon?.cancel();
    unawaited(saveNow());
    unawaited(ScreenAwake().release());
    _hold?.cancel();
    for (final layerPlayer in _layerPlayers.values) {
      layerPlayer.dispose();
    }
    _layerPlayers.clear();
    for (final source in _sources.values) {
      source.removeListener(_onPlayerTick);
      source.dispose();
    }
    _sources.clear();
    overlayField.dispose();
    super.onClose();
  }
}
