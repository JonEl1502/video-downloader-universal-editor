import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/pill_chip.dart';
import '../editor_panels.dart';
import 'size_bar.dart';

/// Options for whichever tool is open. The Text panel carries a real field —
/// what you type is what gets burned into the export.
class ToolPanel extends StatelessWidget {
  const ToolPanel({
    super.key,
    required this.panel,
    required this.activeChip,
    required this.onChip,
    required this.overlayField,
    required this.onOverlayChanged,
    this.hintOverride,
    this.chipsOverride,
    this.sizeBar,
  });

  final EditorPanel panel;
  final String? activeChip;
  final ValueChanged<String> onChip;
  final TextEditingController overlayField;
  final ValueChanged<String> onOverlayChanged;

  /// Replaces the panel's static hint when it needs to say something about
  /// the current selection — which source the level is being set on.
  final String? hintOverride;

  /// Replaces the panel's static options when the tool has modes — Trim shows
  /// a different pair while a cut is being placed.
  final List<String>? chipsOverride;

  /// Shown between the hint and the chips, for tools that size something.
  final SizeBar? sizeBar;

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
              panel.title,
              style: AppTextStyles.sans(
                size: 11.5,
                weight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
            const SizedBox(width: 7),
            // The hint sits beside the title rather than under it: two short
            // lines of chrome above every panel is a lot of a phone screen to
            // spend saying what the panel is.
            Expanded(
              child: Text(
                hintOverride ?? panel.hint,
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
        if (panel.tool == EditorTool.text) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.soft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.line),
            ),
            child: TextField(
              controller: overlayField,
              onChanged: onOverlayChanged,
              cursorColor: AppColors.accent,
              cursorWidth: 1.5,
              maxLines: 2,
              minLines: 1,
              textCapitalization: TextCapitalization.characters,
              style: AppTextStyles.sans(size: 12.5, weight: FontWeight.w600),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Type the on-screen text…',
                hintStyle: AppTextStyles.sans(
                  size: 12.5,
                  color: AppColors.textGhost,
                ),
              ),
            ),
          ),
        ],
        if (sizeBar != null) ...[const SizedBox(height: 6), sizeBar!],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: (chipsOverride ?? panel.chips)
              .map(
                (chip) => PillChip(
                  label: chip,
                  selected: chip == activeChip,
                  onTap: () => onChip(chip),
                  radius: 8,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                ),
              )
              .toList(),
        ),
      ],
    ),
  );
}
