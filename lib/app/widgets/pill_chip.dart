import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'tappable.dart';

/// The one selection affordance used across the app: quality, library filter,
/// tool panel option. Selected fills with the accent (which inverts with the
/// theme); unselected is a soft veil with a hairline.
class PillChip extends StatelessWidget {
  const PillChip({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.mono = false,
    this.bordered = true,
    this.radius = 9,
    this.padding = const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    this.textStyle,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Mono type for measurement-ish chips (quality, ratio).
  final bool mono;
  final bool bordered;
  final double radius;
  final EdgeInsets padding;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : AppColors.textDim;
    final base =
        textStyle ?? (mono ? AppTextStyles.qualityChip : AppTextStyles.chip);

    return Tappable(
      onTap: onTap,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.soft,
          borderRadius: BorderRadius.circular(radius),
          border: bordered
              ? Border.all(
                  color: selected ? AppColors.accent : AppColors.line,
                  width: 1,
                )
              : null,
        ),
        child: Text(label, style: base.copyWith(color: fg)),
      ),
    );
  }
}
