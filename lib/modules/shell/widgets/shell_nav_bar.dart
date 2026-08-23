import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';
import '../../../core/services/download_service.dart';
import '../shell_controller.dart';

/// Three tabs, blurred over the content. The Queue tab carries a dot whenever
/// a transfer is actually moving — read live off [DownloadService].
class ShellNavBar extends StatelessWidget {
  const ShellNavBar({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = Get.find<ShellController>();
    final downloads = Get.find<DownloadService>();

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            10 + MediaQuery.paddingOf(context).bottom,
          ),
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.9),
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: Obx(
            () => Row(
              children: SiphonTab.values.map((tab) {
                final selected = shell.tab.value == tab;
                final showBadge =
                    tab == SiphonTab.queue && downloads.hasActiveTransfer;
                return Expanded(
                  child: Tappable(
                    onTap: () => shell.select(tab),
                    child: _NavItem(
                      label: shell.labelFor(tab),
                      selected: selected,
                      showBadge: showBadge,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.selected,
    required this.showBadge,
  });

  final String label;
  final bool selected;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.accent : AppColors.textDim;

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: selected ? AppColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: fg, width: 1.6),
              ),
            ),
            const SizedBox(height: 5),
            Text(label, style: AppTextStyles.navLabel.copyWith(color: fg)),
          ],
        ),
        if (showBadge)
          Positioned(
            top: -11,
            child: Text(
              '●',
              style: AppTextStyles.badge.copyWith(
                fontSize: 8,
                color: AppColors.accent,
              ),
            ),
          ),
      ],
    );
  }
}
