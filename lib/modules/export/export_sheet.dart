import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/source_badge.dart';
import '../../app/widgets/tappable.dart';
import 'export_controller.dart';

/// Export — canvas, entitlement, destination, go.
///
/// Presented over the editor so the timeline stays visible behind the blur:
/// you are committing this edit, not leaving it.
class ExportSheet extends StatelessWidget {
  const ExportSheet({super.key});

  /// Show over the current route.
  static Future<void> show() => Get.bottomSheet<void>(
    const ExportSheet(),
    isScrollControlled: true,
    isDismissible: true,
    barrierColor: AppColors.sheetScrim,
  );

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ExportController>();

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          20 + MediaQuery.paddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textPrimary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Export', style: AppTextStyles.sheetTitle),
              const SizedBox(height: 3),
              Text(
                c.summary,
                style: AppTextStyles.sans(
                  size: 11.5,
                  color: AppColors.textGhost,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (var i = 0; i < ExportController.presets.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _Preset(
                        label: ExportController.presets[i].label,
                        subtitle: ExportController.presets[i].subtitle,
                        selected: c.ratio == ExportController.presets[i].label,
                        onTap: () =>
                            c.setRatio(ExportController.presets[i].label),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              _ProRow(
                title: c.proRowTitle,
                subtitle: c.proRowSubtitle,
                cta: c.proRowCta,
                onTap: c.togglePro,
              ),
              if (!c.canRender.value) ...[
                const SizedBox(height: 12),
                Text(
                  'No encoder in this build — the original will be sent '
                  'unchanged.',
                  style: AppTextStyles.sans(
                    size: 10.5,
                    height: 1.4,
                    color: AppColors.textDim,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final target in ExportController.shareTargets)
                    _Target(
                      mono: target.mono,
                      name: target.name,
                      badge: target.badge,
                      selected: c.destination.value == target.name,
                      onTap: () => c.setDestination(target.name),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _ExportButton(
                label: c.exportCta,
                progress: c.progress.value,
                isBusy: c.isExporting.value,
                onTap: c.export,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.label,
    required this.progress,
    required this.isBusy,
    required this.onTap,
  });

  final String label;

  /// 0–1 while rendering; fills the button from the left.
  final double progress;
  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: isBusy ? null : onTap,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: double.infinity,
            height: 48,
            color: isBusy ? AppColors.tint : AppColors.accent,
          ),
          if (isBusy)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: constraints.maxWidth * progress,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          Text(
            label,
            style: AppTextStyles.buttonLarge.copyWith(
              color: isBusy && progress < 0.5
                  ? AppColors.textPrimary
                  : AppColors.onAccent,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Target extends StatelessWidget {
  const _Target({
    required this.mono,
    required this.name,
    required this.badge,
    required this.selected,
    required this.onTap,
  });

  final String mono;
  final String name;
  final Color badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: SizedBox(
      width: 58,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: selected ? AppColors.accent : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: SourceBadge(
              mono: mono,
              color: badge,
              size: 44,
              radius: 14,
              textStyle: AppTextStyles.shareMono,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTextStyles.sans(
              size: 10,
              weight: FontWeight.w600,
              color: selected ? AppColors.textPrimary : AppColors.textDim2,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Preset extends StatelessWidget {
  const _Preset({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: selected ? AppColors.tint : AppColors.soft2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? AppColors.accent : AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.mono(
              size: 10,
              weight: FontWeight.w700,
              color: selected ? AppColors.accent : AppColors.textDim3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppTextStyles.sans(size: 10.5, color: AppColors.textGhost),
          ),
        ],
      ),
    ),
  );
}

class _ProRow extends StatelessWidget {
  const _ProRow({
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String cta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.28)),
    ),
    child: Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            'P',
            style: AppTextStyles.mono(
              size: 11,
              weight: FontWeight.w700,
              color: AppColors.onAccent,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.sans(size: 12, weight: FontWeight.w700),
              ),
              Text(
                subtitle,
                style: AppTextStyles.sans(
                  size: 10.5,
                  height: 1.35,
                  color: AppColors.textDim.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tappable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              cta,
              style: AppTextStyles.sans(
                size: 11,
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
