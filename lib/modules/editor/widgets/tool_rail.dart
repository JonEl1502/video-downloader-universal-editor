import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';
import '../editor_panels.dart';

/// The tools across the bottom of the editor.
class ToolRail extends StatelessWidget {
  const ToolRail({
    super.key,
    required this.panels,
    required this.active,
    required this.onSelect,
  });

  final List<EditorPanel> panels;
  final EditorTool active;
  final ValueChanged<EditorTool> onSelect;

  static const Map<EditorTool, IconData> _icons = {
    EditorTool.trim: Icons.content_cut,
    EditorTool.text: Icons.title,
    EditorTool.image: Icons.add_photo_alternate_outlined,
    EditorTool.layers: Icons.dashboard_outlined,
    EditorTool.audio: Icons.graphic_eq,
    EditorTool.look: Icons.tune,
    EditorTool.speed: Icons.speed,
    EditorTool.ratio: Icons.crop,
  };

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    // Eight tools will not fit a phone width at a readable size, so the
    // rail scrolls rather than squeezing every label into an ellipsis.
    child: Row(
      children: [
        for (var i = 0; i < panels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          SizedBox(
            width: 54,
            child: _Tool(
              label: panels[i].label,
              // Never `!` on a lookup keyed by an enum: adding a tool
              // would otherwise throw here during layout, and a widget
              // that throws mid-layout takes its parents down with it.
              icon: _icons[panels[i].tool] ?? Icons.tune,
              selected: panels[i].tool == active,
              onTap: () => onSelect(panels[i].tool),
            ),
          ),
        ],
      ],
    ),
  );
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.accent : AppColors.textDim;

    return Tappable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.tint : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: AppTextStyles.toolLabel.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}
