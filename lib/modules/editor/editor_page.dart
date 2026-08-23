import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/empty_state.dart';
import '../../app/widgets/tappable.dart';
import '../../core/utils/url_utils.dart';
import 'editor_panels.dart';
import 'widgets/canvas_stage.dart';
import 'widgets/layer_tracks.dart';
import 'widgets/layers_panel.dart';
import 'widgets/size_bar.dart';
import '../export/export_sheet.dart';
import 'editor_controller.dart';
import 'widgets/editor_preview.dart';
import 'widgets/inspector_bar.dart';
import 'widgets/clip_track.dart';
import 'widgets/tool_panel.dart';
import 'widgets/tool_rail.dart';

/// Editor — preview, timeline, tool panel, tool rail, over a real file.
class EditorPage extends StatelessWidget {
  const EditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<EditorController>();

    return Scaffold(
      backgroundColor: AppColors.editorBackground,
      // Letting the keyboard shrink the editor just overflows the bottom, so
      // it is allowed to cover the rail instead — you are typing into the
      // panel above it anyway.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        // Deliberately many small Obx rather than one around everything.
        //
        // The playhead moves twenty-five times a second, and one Obx over the
        // whole page meant twenty-five full rebuilds a second — filmstrips,
        // sliders, the verb strip, the tool rail, all of it, to move a line
        // two pixels. Only the preview and the timeline watch the playhead
        // now; everything else rebuilds when its own state changes.
        child: Obx(() {
          final error = c.loadError.value;
          if (error != null) return _Failed(controller: c, error: error);
          if (!c.isReady.value) return _Loading(controller: c);

          return Column(
            children: [
              _Header(controller: c, canExport: true),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      children: [
                        Obx(
                          () => SizedBox(
                            height: _previewHeight(c, box.maxHeight),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Center(child: _preview(c)),
                            ),
                          ),
                        ),
                        Obx(() => _timeline(c)),
                        Obx(() => _panel(c)),
                      ],
                    ),
                  ),
                ),
              ),
              Obx(
                () => Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: ToolRail(
                    panels: c.panels,
                    active: c.tool.value,
                    onSelect: c.setTool,
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.controller, required this.error});

  final EditorController controller;
  final String error;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Header(controller: controller, canExport: false),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: EmptyState(
            title: 'Cannot open this',
            body: error,
            actionLabel: 'Back to library',
            onAction: controller.backToLibrary,
          ),
        ),
      ),
    ],
  );
}

class _Loading extends StatelessWidget {
  const _Loading({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Header(controller: controller, canExport: false),
      Expanded(
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: AppColors.textDim3,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _preview(EditorController c) => EditorPreview(
  ratio: c.ratio,
  // The grade of whatever the playhead is over, not the piece's — a block
  // that grades itself has to look graded here too.
  look: c.activeLook,
  timecode: c.timecode,
  showWatermark: c.showWatermark,
  showTimecode: !c.isPhoto,
  imagePath: c.isPhoto ? c.item.path : c.stillPath,
  layout: c.layout.value,
  panels: _panels(c),
  overlays: _overlays(c),
  onSelectPiece: c.selectEditLayer,
  onMoveOverlayPiece: c.moveLayerOverlay,
  activeLayer: c.activeLayer.value,
  onSelectLayer: c.selectLayer,
  overlayText: c.overlayText.value,
  textX: c.textX.value,
  textY: c.textY.value,
  textScale: c.textScale.value,
  onMoveText: c.moveText,
  overlayImagePath: c.overlayImagePath.value,
  imageX: c.imageX.value,
  imageY: c.imageY.value,
  imageScale: c.imageScale.value,
  onMoveImage: c.moveImage,
);

/// Transport reading, the running order, and everything stacked under it.
Widget _timeline(EditorController c) {
  // Read the observable first and test it second: `isPhoto || !open` would
  // short-circuit past the only Rx in the closure on a photo, and an Obx that
  // watches nothing throws rather than simply never updating.
  final open = c.timelineOpen.value;
  if (c.isPhoto || !open) return const SizedBox.shrink();

  return Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
          child: Row(
            children: [
              // Two questions, two buttons: does the piece work, and does
              // this one thing work.
              _Transport(
                icon: c.playing.value && c.scope.value == PlayScope.all
                    ? Icons.pause
                    : Icons.play_arrow,
                label: 'All',
                active: c.scope.value == PlayScope.all,
                onTap: () => c.playing.value && c.scope.value == PlayScope.all
                    ? c.togglePlay()
                    : c.playAll(),
              ),
              const SizedBox(width: 5),
              if (c.hasSelection)
                _Transport(
                  icon: c.playing.value && c.scope.value == PlayScope.selection
                      ? Icons.pause
                      : Icons.repeat_one,
                  label: 'This',
                  active: c.scope.value == PlayScope.selection,
                  onTap: () =>
                      c.playing.value && c.scope.value == PlayScope.selection
                      ? c.togglePlay()
                      : c.playHeld(),
                ),
              const SizedBox(width: 9),
              Text(
                c.timecode,
                style: AppTextStyles.mono(
                  size: 10,
                  weight: FontWeight.w700,
                  color: AppColors.textDim3,
                ),
              ),
              const Spacer(),
              Text(
                c.trimLabel.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.mono(size: 9, color: AppColors.textFaint),
              ),
            ],
          ),
        ),
        ClipTrack(
          clips: _clips(c),
          playhead: c.playheadFraction,
          selectedIndex: c.selectedClipIndex.value,
          onSelect: c.selectClip,
          onScrub: c.scrub,
          onReorder: c.moveClip,
          onLift: (index, above) => c.liftClipToLayer(index, above: above),
          onTrimStart: c.dragClipStart,
          onTrimEnd: c.dragClipEnd,
          onDragCutStart: c.isMoving.value ? c.dragMoveStart : c.dragCutStart,
          onDragCutEnd: c.isMoving.value ? c.dragMoveEnd : c.dragCutEnd,
          isCutting: c.isCutting.value,
          isMoving: c.isMoving.value,
          cutStart: c.fractionOfPiece(
            c.isMoving.value ? c.moveStart.value : c.cutStart.value,
          ),
          cutEnd: c.fractionOfPiece(
            c.isMoving.value ? c.moveEnd.value : c.cutEnd.value,
          ),
          pieceDuration: c.playDuration,
        ),
        LayerTracks(
          layers: c.layers.toList(),
          // The same ruler the clip track uses. Two scales stacked on one
          // playhead put every bar in the wrong place.
          timelineDuration: c.playDuration,
          playhead: c.playheadFraction,
          selectedId: c.selectedLayerId.value,
          onNudge: c.nudgeLayer,
          onSelect: c.selectEditLayer,
          onTrimStart: c.dragLayerTrimStart,
          onTrimEnd: c.dragLayerTrimEnd,
          framesFor: c.framesForLayer,
          onScrub: c.scrub,
          audioLabel: c.muted.value
              ? 'AUDIO · muted'
              : 'AUDIO · ${(c.volume.value * 100).round()}%',
          hasText: (c.overlayText.value ?? '').isNotEmpty,
          overlayImagePath: c.overlayImagePath.value,
        ),
      ],
    ),
  );
}

/// Whichever tool is open, over whatever is in hand.
Widget _panel(EditorController c) {
  if (!c.panelOpen.value) return const SizedBox.shrink();

  return Padding(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
    child: switch (c.tool.value) {
      // Clips gets the inspector: it is the tool with three different
      // subjects and a verb list far too long to read as words.
      EditorTool.trim => _inspector(c),
      EditorTool.layers => LayersPanel(
        layout: c.layout.value,
        layers: c.layers.toList(),
        baseLabel: c.item.title,
        selectedId: c.selectedLayerId.value,
        onLayout: c.setLayout,
        onSelect: c.selectEditLayer,
        onRemove: c.deleteLayer,
        onFloat: c.addFloatingClip,
        onPanel: c.addPanelClip,
        onSound: c.addSoundBed,
        onRecord: c.recordCamera,
        onToggleFill: c.toggleLayerFill,
        selectedScale: c.inspectorScale,
        onScale: (value) =>
            c.setLayerScale(c.selectedLayerId.value ?? '', value),
      ),
      _ => ToolPanel(
        panel: c.panel,
        activeChip: c.activeChip,
        onChip: c.tapChip,
        overlayField: c.overlayField,
        onOverlayChanged: c.setOverlayText,
        chipsOverride: c.currentChips,
        sizeBar: switch (c.tool.value) {
          // Whichever source is in hand gets its own level: three clips
          // from three recordings are three levels, and one setting for
          // all of them is one right and two wrong.
          EditorTool.audio => SizeBar(
            value: c.selectedMuted ? 0 : c.selectedVolume,
            min: 0,
            max: 2,
            label: 'Level',
            format: (v) => v == 0 ? 'muted' : '${(v * 100).round()}%',
            onChanged: (v) => c.setSelectedAudio(isMuted: false, level: v),
          ),
          EditorTool.text when c.overlayText.value != null => SizeBar(
            value: c.textScale.value,
            min: 0.4,
            max: 4,
            onChanged: c.setTextScale,
          ),
          EditorTool.image when c.overlayImagePath.value != null => SizeBar(
            value: c.imageScale.value,
            min: 0.05,
            max: 1,
            onChanged: c.setImageScale,
          ),
          _ => null,
        },
        // Every tool says which source it is about to change, so a grade or a
        // level is never quietly applied to the wrong one.
        hintOverride: switch (c.tool.value) {
          EditorTool.audio => 'Level for ${c.selectedLabel}.',
          EditorTool.look => 'Grading ${c.selectedLabel}.',
          EditorTool.ratio =>
            c.hasSelection
                ? 'How ${c.selectedLabel} sits in the canvas. Deselect to '
                      'change the canvas itself.'
                : 'The canvas for the whole export.',
          _ => null,
        },
      ),
    },
  );
}

/// One transport button: an icon, a word, and whether it is the one running.
class _Transport extends StatelessWidget {
  const _Transport({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
      decoration: BoxDecoration(
        color: active
            ? AppColors.selection.withValues(alpha: 0.16)
            : AppColors.soft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active ? AppColors.selection : AppColors.line,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: active ? AppColors.selection : AppColors.textDim3,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTextStyles.sans(
              size: 9.5,
              weight: FontWeight.w700,
              color: active ? AppColors.selection : AppColors.textDim3,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The control surface for whatever is in hand.
InspectorBar _inspector(EditorController c) {
  final subject = c.inspectorSubject;
  final scale = c.inspectorScale;

  return InspectorBar(
    icon: subject.icon,
    title: subject.title,
    subtitle: subject.subtitle,
    onClear: c.hasSelection ? c.clearSelection : null,
    level: SizeBar(
      value: c.selectedMuted ? 0 : c.selectedVolume,
      min: 0,
      max: 2,
      label: 'Level',
      format: (v) => v == 0 ? 'muted' : '${(v * 100).round()}%',
      onChanged: (v) => c.setSelectedAudio(isMuted: false, level: v),
    ),
    size: scale == null
        ? null
        : SizeBar(
            value: scale,
            min: 0.1,
            max: 1,
            label: c.isMoving.value ? 'Grows to' : 'Size',
            onChanged: c.setInspectorScale,
          ),
    actions: [
      for (final action in c.inspectorActions)
        InspectorAction(
          icon: action.icon,
          label: action.label,
          onTap: action.run,
          tone: action.danger ? ActionTone.danger : ActionTone.normal,
        ),
    ],
  );
}

/// How much room the preview gets.
///
/// With the tools folded away it takes the lot — that is what focus mode is
/// for. Otherwise it takes a fixed share, so the same clip is the same size
/// whichever panel is open, and a tall panel pushes the page down rather than
/// shrinking the thing being judged. The floor is what stops a short screen
/// from producing a preview too small to judge anything by.
double _previewHeight(EditorController c, double available) {
  // Defensive: a share of an unbounded height is unbounded, and a SizedBox
  // that tall takes the whole page down with it.
  final room = available.isFinite ? available : 420.0;
  if (c.isFocused) return room;
  final share = room * 0.46;
  return share < 200 ? (room < 200 ? room : 200) : share;
}

/// The running order, ready to draw.
///
/// Frames come out of the filmstrip taken across whichever file the block
/// plays from: a block shows the slice of it that block covers, so cutting a
/// clip in two gives two blocks that each still show their own footage — for
/// free, and without waiting on the thumbnailer again. A still is its own
/// thumbnail.
List<ClipView> _clips(EditorController c) {
  final total = c.playDuration.inMilliseconds;
  if (total <= 0) return const [];

  final views = <ClipView>[];
  var elapsed = 0;

  for (final clip in c.clips) {
    final length = clip.length.inMilliseconds;
    final path = clip.sourcePath;
    final frames = <String>[];

    if (clip.isPhoto) {
      if (path != null) frames.add(path);
    } else {
      final strip = c.stripFor(path);
      final source = c.sourceLengthOf(path).inMilliseconds;

      if (strip.isNotEmpty && source > 0) {
        final first = (clip.start.inMilliseconds / source * strip.length)
            .floor()
            .clamp(0, strip.length - 1);
        final last = (clip.end.inMilliseconds / source * strip.length)
            .ceil()
            .clamp(first + 1, strip.length);
        frames.addAll(strip.sublist(first, last));
      }
    }

    views.add(
      ClipView(
        start: elapsed / total,
        end: (elapsed + length) / total,
        length: clip.length,
        label: clip.label,
        frames: frames,
        isBase: clip.isBase,
        isPhoto: clip.isPhoto,
        marked: c.isMarked(views.length),
      ),
    );
    elapsed += length;
  }

  return views;
}

/// The base clip is always panel zero; added panels fill the rest of the grid.
List<StagePiece> _panels(EditorController c) => [
  StagePiece(
    id: null,
    // Whatever the playhead is on, not whatever the editor was opened on —
    // a clip added before or after this one has to be visible too.
    player: c.activePlayer,
    imagePath: c.isPhoto ? c.item.path : c.stillPath,
    label: c.item.title,
    selected: c.selectedLayerId.value == null,
  ),
  ...c.panelLayers.map(
    (layer) => StagePiece(
      id: layer.id,
      player: c.playerFor(layer.id),
      imagePath: layer.kind == MediaKind.photo ? layer.sourcePath : null,
      label: layer.label,
      selected: c.selectedLayerId.value == layer.id,
      fill: layer.fill,
      live: c.isLayerLive(layer),
      look: layer.look,
    ),
  ),
];

List<StagePiece> _overlays(EditorController c) => c.overlayLayers.map((layer) {
  // Where it is *now*, not where it was put: a layer with a move on it is
  // somewhere different at every moment, and the preview has to be able
  // to show that or the move cannot be judged until export.
  final at = c.placementOf(layer);

  return StagePiece(
    id: layer.id,
    player: c.playerFor(layer.id),
    imagePath: layer.kind == MediaKind.photo ? layer.sourcePath : null,
    label: layer.label,
    x: at.x,
    y: at.y,
    scale: at.scale,
    selected: c.selectedLayerId.value == layer.id,
    fill: layer.fill,
    live: c.isLayerLive(layer),
    look: layer.look,
  );
}).toList();

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.canExport});

  final EditorController controller;
  final bool canExport;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    child: Row(
      children: [
        Tappable(
          onTap: controller.backToLibrary,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left, size: 18, color: AppColors.textDim3),
              const SizedBox(width: 2),
              Text(
                'Library',
                style: AppTextStyles.buttonQuiet.copyWith(
                  color: AppColors.textDim3,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Text(
            canExport ? controller.editTitle : '',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.editorEyebrow,
          ),
        ),
        if (canExport && !controller.isPhoto) ...[
          Tappable(
            onTap: controller.openReview,
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              child: Icon(
                Icons.play_circle_outline,
                size: 19,
                color: AppColors.textDim3,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Tappable(
            onTap: controller.toggleFocus,
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              // The one thing in the header that watches state, so it is the
              // only thing that needs to rebuild when the tools fold away.
              child: Obx(
                () => Icon(
                  controller.isFocused
                      ? Icons.fullscreen_exit
                      : Icons.fullscreen,
                  size: 19,
                  color: AppColors.textDim3,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (canExport)
          Tappable(
            onTap: () async {
              await controller.pauseForSheet();
              await ExportSheet.show();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Export',
                style: AppTextStyles.sans(
                  size: 12,
                  weight: FontWeight.w700,
                  color: AppColors.onAccent,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
