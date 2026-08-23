import 'package:all_video_downloader/core/utils/url_utils.dart';
import 'package:all_video_downloader/data/models/download_task.dart';
import 'package:flutter_test/flutter_test.dart';

DownloadTask taskWith({
  DownloadStatus status = DownloadStatus.queued,
  int received = 0,
  int total = 0,
}) =>
    DownloadTask(
      id: 'a',
      url: 'https://cdn.example/clip.mp4',
      title: 'Clip',
      source: 'LINK',
      quality: 'Original',
      kind: MediaKind.video,
      savePath: '/tmp/Clip.mp4',
      createdAt: DateTime(2026, 8, 19),
      status: status,
      receivedBytes: received,
      totalBytes: total,
    );

void main() {
  test('progress is null until the server declares a length', () {
    expect(taskWith(received: 500).progress, isNull);
    expect(taskWith(received: 500, total: 1000).progress, 0.5);
  });

  test('progress cannot exceed one even if the server undercounts', () {
    expect(taskWith(received: 1500, total: 1000).progress, 1.0);
  });

  test('the partial file sits beside the final path', () {
    expect(taskWith().partPath, '/tmp/Clip.mp4.part');
  });

  test('a task caught mid-flight comes back as queued, not running', () {
    final json = taskWith(status: DownloadStatus.running, received: 400).toJson();
    final restored = DownloadTask.fromJson(json);

    expect(restored.status, DownloadStatus.queued);
    // The bytes already on disk survive, so the resume can range-request.
    expect(restored.receivedBytes, 400);
  });

  test('other states round-trip unchanged', () {
    for (final status in [
      DownloadStatus.completed,
      DownloadStatus.paused,
      DownloadStatus.failed,
    ]) {
      final restored = DownloadTask.fromJson(taskWith(status: status).toJson());
      expect(restored.status, status);
    }
  });
}
