import 'package:get/get.dart';

import '../../app/widgets/app_notice.dart';
import '../../core/services/clipboard_service.dart';
import '../../core/services/download_service.dart';
import '../../core/services/resolver_service.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/download_task.dart';
import '../shell/shell_controller.dart';

/// A view onto the live queue. The transfers themselves belong to
/// [DownloadService], which keeps running whatever tab is on screen.
class QueueController extends GetxController {
  final DownloadService _downloads = Get.find<DownloadService>();
  final ShellController _shell = Get.find<ShellController>();
  final ClipboardService _clipboard = ClipboardService();
  final ResolverService _resolver = ResolverService();

  /// True while a batch paste is being resolved.
  final RxBool isAddingBatch = false.obs;

  RxList<DownloadTask> get tasks => _downloads.queue;

  String get summary => _downloads.summary;

  bool get hasCompleted => _downloads.completedCount > 0;

  /// 'YOUTUBE · 1080p · 12.4 MB of 48.6 MB'
  String lineFor(DownloadTask task) {
    final parts = <String>[task.source, task.quality];
    if (task.isDone) {
      parts.add(Formatters.bytes(task.totalBytes));
    } else if (task.needsYtDlp) {
      // yt-dlp is muxing several streams, so a byte count would be fiction.
      parts.add('merging streams');
    } else if (task.totalBytes > 0) {
      parts.add(
        '${Formatters.bytes(task.receivedBytes)} of '
        '${Formatters.bytes(task.totalBytes)}',
      );
    } else if (task.receivedBytes > 0) {
      parts.add(Formatters.bytes(task.receivedBytes));
    }
    return parts.join(' · ');
  }

  /// The right-hand status word, mirroring the design's DONE / QUEUED / 62%.
  String progressLabelFor(DownloadTask task) => switch (task.status) {
    DownloadStatus.completed => 'DONE',
    DownloadStatus.queued => 'QUEUED',
    DownloadStatus.paused => 'PAUSED',
    DownloadStatus.failed => 'FAILED',
    DownloadStatus.canceled => 'STOPPED',
    DownloadStatus.running =>
      task.progress == null ? '···' : '${(task.progress! * 100).round()}%',
  };

  /// Time remaining for the task in flight, when we know enough to say.
  String? etaFor(DownloadTask task) {
    if (!task.isRunning || task.needsYtDlp || task.totalBytes <= 0) return null;
    final rate = _downloads.speed.value;
    if (rate <= 0) return null;
    return Formatters.eta(task.remainingBytes, rate);
  }

  void pause(DownloadTask task) => _downloads.pause(task);
  void resume(DownloadTask task) => _downloads.resume(task);
  Future<void> cancel(DownloadTask task) => _downloads.cancel(task);
  Future<void> clearCompleted() => _downloads.clearCompleted();

  void goToIntake() => _shell.showGet();

  /// Resolve every link on the clipboard and queue them in one go.
  Future<void> addBatchFromClipboard() async {
    if (isAddingBatch.value) return;

    final text = await _clipboard.readText();
    if (text == null) {
      AppNotice.show('Nothing on the clipboard.');
      return;
    }

    final links = RegExp(
      r'https?://[^\s<>"]+',
      caseSensitive: false,
    ).allMatches(text).map((m) => m.group(0)!).toSet().toList();

    if (links.isEmpty) {
      AppNotice.show('No links on the clipboard.');
      return;
    }

    isAddingBatch.value = true;
    var queued = 0;
    final failures = <String>[];

    try {
      for (final link in links) {
        try {
          final media = await _resolver.resolve(link);
          await _downloads.enqueue(media, media.renditions.first);
          queued++;
        } on ResolverException catch (e) {
          failures.add(ErrorText.humanize(e.message));
        } catch (e) {
          failures.add(ErrorText.humanize(e));
        }
      }
    } finally {
      isAddingBatch.value = false;
    }

    if (queued == 0) {
      AppNotice.show(
        failures.isEmpty ? 'Nothing could be queued.' : failures.first,
        isError: true,
      );
      return;
    }

    AppNotice.show(
      failures.isEmpty
          ? 'Queued $queued ${queued == 1 ? 'link' : 'links'}.'
          : 'Queued $queued of ${links.length}; '
                '${failures.length} could not be read.',
    );
  }
}
