import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Rounded monogram square for a source — 'IG', 'YT', 'X'.
class SourceBadge extends StatelessWidget {
  const SourceBadge({
    super.key,
    required this.mono,
    required this.color,
    this.size = 26,
    this.radius = 8,
    this.textStyle,
  });

  final String mono;
  final Color color;
  final double size;
  final double radius;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.swatch(color),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Text(
      mono,
      style: (textStyle ?? AppTextStyles.sourceMono).copyWith(
        color: AppColors.onSwatch(color),
      ),
    ),
  );
}
