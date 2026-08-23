import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/pill_chip.dart';
import '../../../app/widgets/tappable.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/edit_layer.dart';
import 'size_bar.dart';

/// The Layers panel: how the canvas is divided, and what is in it.
///
/// The base clip is listed alongside the added ones because it is a source
/// like any other — it can be selected, and its level set, the same way.
class LayersPanel extends StatelessWidget {
  const LayersPanel({
    super.key,
    required this.layout,
    required this.layers,
    required this.baseLabel,
    required this.selectedId,
    required this.onLayout,
    required this.onSelect,
    required this.onRemove,
    required this.onFloat,
    required this.onPanel,
    required this.onSound,
    required this.onRecord,
    required this.onToggleFill,
    required this.onScale,
    this.selectedScale,
  });

  final CanvasLayout layout;
  final List<EditLayer> layers;

  /// The base clip's name, shown as the first row.
  final String baseLabel;

  /// Null selects the base clip.
  final String? selectedId;

  final ValueChanged<CanvasLayout> onLayout;
  final ValueChanged<String?> onSelect;
  final ValueChanged<String> onRemove;

  /// Bring a clip in over the video, draggable on the canvas.
  final VoidCallback onFloat;

  /// Bring a clip into a cell of the split grid.
  final VoidCallback onPanel;

  /// Bring in something to be heard and not seen.
  final VoidCallback onSound;

  final VoidCallback onRecord;

  /// Flip a clip between fitting its cell whole and filling it.
  final ValueChanged<String> onToggleFill;

  /// Set only when a floating clip is selected — panels are sized by the grid.
  final double? selectedScale;
  final ValueChanged<double> onScale;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              'Layers',
              style: AppTextStyles.sans(
                size: 11.5,
                weight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'Float a clip over the video, or split the canvas.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sans(
                  size: 9.5,
                  height: 1.3,
                  color: AppColors.textGhost,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < CanvasLayout.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                PillChip(
                  label: CanvasLayout.values[i].label,
                  selected: CanvasLayout.values[i] == layout,
                  onTap: () => onLayout(CanvasLayout.values[i]),
                  radius: 8,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        // The page scrolls, so this lists every source in full. A scroll
        // view inside a scroll view would swallow the flick that was meant
        // for the page.
        Column(
          children: [
            _LayerRow(
              label: baseLabel,
              role: 'base clip',
              selected: selectedId == null,
              onTap: () => onSelect(null),
            ),
            for (final layer in layers) ...[
              const SizedBox(height: 6),
              _LayerRow(
                label: layer.label,
                role: _describe(layer),
                selected: selectedId == layer.id,
                onTap: () => onSelect(layer.id),
                onRemove: () => onRemove(layer.id),
                fill: layer.fill,
                onToggleFill: () => onToggleFill(layer.id),
              ),
            ],
          ],
        ),
        if (selectedScale != null) ...[
          const SizedBox(height: 6),
          SizeBar(
            value: selectedScale!,
            min: 0.1,
            max: 1,
            label: 'Clip size',
            onChanged: onScale,
          ),
        ],
        const SizedBox(height: 10),
        // Named for what they do to the canvas, and small enough to sit on
        // one line. The old pair of rows of full-width cards spent a third of
        // the panel on four words.
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Action(
              icon: Icons.picture_in_picture_alt_outlined,
              label: 'Float',
              onTap: onFloat,
            ),
            _Action(
              icon: Icons.dashboard_outlined,
              label: 'Panel',
              onTap: onPanel,
            ),
            _Action(icon: Icons.graphic_eq, label: 'Sound', onTap: onSound),
            _Action(
              icon: Icons.videocam_outlined,
              label: 'Record',
              onTap: onRecord,
            ),
          ],
        ),
      ],
    ),
  );

  /// What this layer is doing, and when it comes in.
  static String _describe(EditLayer layer) {
    final role = switch (layer.role) {
      LayerRole.panel => 'panel',
      LayerRole.overlay => layer.isCamera ? 'camera' : 'floating',
      LayerRole.audio => 'audio',
    };
    if (layer.offset == Duration.zero) return role;
    return '$role · from ${Formatters.timecode(layer.offset)}';
  }
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({
    required this.label,
    required this.role,
    required this.selected,
    required this.onTap,
    this.onRemove,
    this.fill = false,
    this.onToggleFill,
  });

  final String label;
  final String role;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  /// Whether this clip fills its cell or fits whole inside it.
  final bool fill;
  final VoidCallback? onToggleFill;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 6, 6),
      decoration: BoxDecoration(
        color: selected ? AppColors.selectionTint : AppColors.soft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected ? AppColors.selection : AppColors.line,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.sans(size: 11, weight: FontWeight.w600),
                ),
                Text(role, style: AppTextStyles.metaTiny),
              ],
            ),
          ),
          if (onToggleFill != null)
            Tappable(
              onTap: onToggleFill,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  fill ? Icons.crop_free : Icons.fit_screen_outlined,
                  size: 14,
                  color: fill ? AppColors.accent : AppColors.textGhost,
                ),
              ),
            ),
          if (onRemove != null)
            Tappable(
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.close, size: 14, color: AppColors.textGhost),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.textDim3),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.sans(
              size: 10.5,
              weight: FontWeight.w600,
              color: AppColors.textDim3,
            ),
          ),
        ],
      ),
    ),
  );
}
