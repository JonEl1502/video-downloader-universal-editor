import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/confirm_delete.dart';
import '../../../app/widgets/tappable.dart';
import '../../../core/services/library_service.dart';
import '../../../core/services/project_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/saved_project.dart';

/// Edits in progress, to be picked up again.
///
/// An edit is worth more than the export it has not become yet, and until now
/// it lived only for as long as the screen did. These are the ones with real
/// work in them — an untouched clip is not a project and is never listed.
class ProjectsSheet extends StatelessWidget {
  const ProjectsSheet({super.key});

  static Future<void> show() => Get.bottomSheet<void>(
    const ProjectsSheet(),
    isScrollControlled: true,
    barrierColor: AppColors.sheetScrim,
  );

  @override
  Widget build(BuildContext context) {
    final projects = Get.find<ProjectService>();
    final library = Get.find<LibraryService>();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        14 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Obx(() {
        final saved = projects.projects.toList();

        return Column(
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
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('Projects', style: AppTextStyles.sheetTitle),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Edits in progress. Opening one puts you back where you '
                    'left off.',
                    maxLines: 2,
                    style: AppTextStyles.sans(
                      size: 10.5,
                      height: 1.3,
                      color: AppColors.textGhost,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (saved.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 26),
                child: Text(
                  'Nothing on the go. Edit a clip and it will be waiting here.',
                  style: AppTextStyles.sans(
                    size: 12.5,
                    color: AppColors.textDim,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: saved.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) => _Row(
                    project: saved[i],
                    onOpen: () {
                      final item = library.items.firstWhereOrNull(
                        (l) => l.path == saved[i].itemPath,
                      );
                      Get.back<void>();
                      if (item == null) {
                        unawaited(projects.prune());
                        return;
                      }
                      unawaited(
                        Get.toNamed<void>(AppRoutes.editor, arguments: item),
                      );
                    },
                    onForget: () => unawaited(
                      ConfirmDelete.show(
                        title: '',
                        heading: 'Discard this project?',
                        body:
                            '${saved[i].title} goes back to being an '
                            'unedited clip. The clip itself is untouched.',
                        confirmLabel: 'Discard',
                        onConfirm: () => projects.forget(saved[i].itemPath),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.project,
    required this.onOpen,
    required this.onForget,
  });

  final SavedProject project;
  final VoidCallback onOpen;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final clips = project.clips.length;
    final layers = project.layers.length;

    return Tappable(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.sans(
                      size: 12,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      Formatters.duration(project.duration),
                      '$clips ${clips == 1 ? 'clip' : 'clips'}',
                      if (layers > 0)
                        '$layers ${layers == 1 ? 'layer' : 'layers'}',
                      Formatters.age(project.updatedAt),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.metaTiny,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Tappable(
              onTap: onForget,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.close, size: 14, color: AppColors.textGhost),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
