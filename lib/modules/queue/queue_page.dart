import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/empty_state.dart';
import '../../app/widgets/tappable.dart';
import 'queue_controller.dart';
import 'widgets/queue_row.dart';

/// Queue tab — what is landing right now.
class QueuePage extends StatelessWidget {
  const QueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<QueueController>();

    return Obx(
      () => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Queue', style: AppTextStyles.screenTitle),
              const Spacer(),
              Flexible(
                child: Text(
                  c.summary,
                  style: AppTextStyles.meta,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (c.tasks.isEmpty)
            EmptyState(
              title: 'Nothing in flight',
              body:
                  'Paste a link on the Get tab and it lands here, with '
                  'progress you can pause and pick back up.',
              actionLabel: 'Go to Get',
              onAction: c.goToIntake,
            )
          else ...[
            const SizedBox(height: 16),
            for (final task in c.tasks) ...[
              QueueRow(
                task: task,
                line: c.lineFor(task),
                progressLabel: c.progressLabelFor(task),
                eta: c.etaFor(task),
                onPause: () => c.pause(task),
                onResume: () => c.resume(task),
                onCancel: () => c.cancel(task),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 4),
            Tappable(
              onTap: c.addBatchFromClipboard,
              child: Container(
                alignment: Alignment.center,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.textPrimary.withValues(alpha: 0.13),
                  ),
                ),
                child: c.isAddingBatch.value
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: AppColors.textDim3,
                        ),
                      )
                    : Text(
                        '+ Add batch from clipboard',
                        style: AppTextStyles.sans(
                          size: 12.5,
                          weight: FontWeight.w600,
                          color: AppColors.textDim3,
                        ),
                      ),
              ),
            ),
            if (c.hasCompleted) ...[
              const SizedBox(height: 10),
              Center(
                child: Tappable(
                  onTap: c.clearCompleted,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Clear finished',
                      style: AppTextStyles.sans(
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: AppColors.textGhost,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
