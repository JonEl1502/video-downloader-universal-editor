import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../app/widgets/tappable.dart';
import '../../../data/models/download_task.dart';

/// One transfer, with the controls that make it a transfer rather than a
/// progress animation: pause, resume, retry, remove.
class QueueRow extends StatelessWidget {
  const QueueRow({
    super.key,
    required this.task,
    required this.line,
    required this.progressLabel,
    required this.eta,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
  });

  final DownloadTask task;
  final String line;
  final String progressLabel;
  final String? eta;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(
        color: task.isFailed
            ? AppColors.textPrimary.withValues(alpha: 0.28)
            : AppColors.hairline,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PosterImage(gradient: task.thumb, width: 44, height: 44),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: AppTextStyles.cardTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    line,
                    style: AppTextStyles.metaSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  progressLabel,
                  style: AppTextStyles.progress.copyWith(
                    color: task.isDone ? AppColors.accent : AppColors.textDim2,
                  ),
                ),
                if (eta != null) ...[
                  const SizedBox(height: 2),
                  Text(eta!, style: AppTextStyles.metaTiny),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 11),
        _ProgressBar(task: task),
        if (task.isFailed && task.error != null) ...[
          const SizedBox(height: 9),
          // Two lines is the ceiling: a failure explains itself here, it
          // does not paste a log into the queue.
          Text(
            task.error!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.sans(
              size: 10.5,
              height: 1.35,
              color: AppColors.textDim,
            ),
          ),
        ],
        if (task.isActive || task.isFailed) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if ((task.isRunning || task.isQueued) && task.canPause)
                _Action(label: 'Pause', onTap: onPause)
              else if (task.isPaused)
                _Action(label: 'Resume', onTap: onResume)
              else if (task.isFailed)
                _Action(label: 'Retry', onTap: onResume),
              const SizedBox(width: 7),
              _Action(label: 'Remove', onTap: onCancel),
            ],
          ),
        ],
      ],
    ),
  );
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context) {
    final progress = task.progress;

    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 3,
        // A server that will not give a length gets an indeterminate bar
        // rather than a percentage we would be making up.
        child: progress == null && task.isRunning
            ? LinearProgressIndicator(
                backgroundColor: AppColors.track,
                color: AppColors.accent,
                minHeight: 3,
              )
            : LayoutBuilder(
                builder: (context, constraints) => Stack(
                  children: [
                    Container(height: 3, color: AppColors.track),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.linear,
                      height: 3,
                      width: constraints.maxWidth * (progress ?? 0),
                      color: task.isFailed
                          ? AppColors.textDim
                          : AppColors.accent,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Text(
        label,
        style: AppTextStyles.sans(
          size: 11,
          weight: FontWeight.w600,
          color: AppColors.textDim3,
        ),
      ),
    ),
  );
}
