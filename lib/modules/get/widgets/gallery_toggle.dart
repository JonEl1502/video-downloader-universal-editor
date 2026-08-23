import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// Where saved files end up. Siphon always keeps its own copy in app storage;
/// this decides whether a second copy goes into the camera roll, which is the
/// only thing here that needs a system permission.
class GalleryToggle extends StatelessWidget {
  const GalleryToggle({super.key, required this.value, required this.onToggle});

  final bool value;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onToggle,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 17,
            color: AppColors.textPrimary,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Also save to camera roll',
                  style: AppTextStyles.cardTitle,
                ),
                const SizedBox(height: 2),
                Text(
                  value
                      ? 'Downloads appear in your gallery too.'
                      : 'Downloads stay inside Siphon only.',
                  style: AppTextStyles.bodyDim,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _Switch(value: value),
        ],
      ),
    ),
  );
}

class _Switch extends StatelessWidget {
  const _Switch({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOut,
    width: 40,
    height: 24,
    padding: const EdgeInsets.all(3),
    alignment: value ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(
      color: value ? AppColors.accent : AppColors.soft,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: value ? AppColors.accent : AppColors.line),
    ),
    child: Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: value ? AppColors.onAccent : AppColors.textDim,
      ),
    ),
  );
}
