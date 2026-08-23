import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/source_badge.dart';
import '../../../app/widgets/tappable.dart';
import '../../../data/models/source_def.dart';

/// The platforms Siphon recognises, three across. Tapping one tells the field
/// what a link from there looks like.
class SourceGrid extends StatelessWidget {
  const SourceGrid({super.key, required this.sources, required this.onPick});

  final List<SourceDef> sources;
  final ValueChanged<SourceDef> onPick;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: EdgeInsets.zero,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: sources.length,
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      mainAxisExtent: 76,
    ),
    itemBuilder: (context, i) {
      final source = sources[i];
      return Tappable(
        onTap: () => onPick(source),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SourceBadge(mono: source.mono, color: source.badge),
              const SizedBox(height: 7),
              Text(
                source.name,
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
    },
  );
}
