import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';

/// A continuous control with its reading above it.
///
/// Replaces a pair of bigger/smaller buttons: sizing something on a canvas, or
/// setting a level against everything else in the mix, is a judgement about
/// how it looks or sounds, and stepping towards it in fixed jumps makes you
/// fight the control instead of the composition.
///
/// Deliberately short. Material's slider reserves room for a touch overlay
/// twice the height of the track, which is most of a panel on a phone for a
/// control that is one line of information.
class SizeBar extends StatelessWidget {
  const SizeBar({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.label = 'Size',
    this.format,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String label;

  /// How the reading is written. Defaults to a multiplier of [min], which is
  /// how a size reads; a level reads as a percentage.
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Text(
            label.toUpperCase(),
            style: AppTextStyles.mono(
              size: 8.5,
              weight: FontWeight.w700,
              letterSpacing: 1,
              color: AppColors.textGhost,
            ),
          ),
          const Spacer(),
          Text(
            format?.call(value) ?? '${(value / min).toStringAsFixed(1)}×',
            style: AppTextStyles.mono(
              size: 8.5,
              weight: FontWeight.w700,
              color: AppColors.textDim3,
            ),
          ),
        ],
      ),
      // Tall enough to catch a thumb, thin enough not to cost the preview a
      // line. Eighteen was the track's height rather than a target's, and a
      // control you have to aim at is a control that does not move.
      SizedBox(
        height: 30,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: 2.5,
            activeTrackColor: AppColors.selection,
            inactiveTrackColor: AppColors.track,
            thumbColor: AppColors.selection,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            overlayColor: AppColors.selection.withValues(alpha: 0.14),
            trackShape: const RectangularSliderTrackShape(),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ),
    ],
  );
}
