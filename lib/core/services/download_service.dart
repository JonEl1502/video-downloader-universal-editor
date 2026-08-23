import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:extractor/extractor.dart' show OperationStatus;
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/detected_media.dart';
import '../../data/models/download_task.dart';
import '../../data/models/library_item.dart';
import '../../data/models/media_rendition.dart';
import '../utils/error_text.dart';
import '../utils/formatters.dart';
import '../utils/url_utils.dart';
import 'export_service.dart';
import 'file_service.dart';
import 'http_service.dart';
import 'library_service.dart';
import 'media_service.dart';
import 'storage_service.dart';
import 'thumbnail_service.dart';
import 'ytdlp_service.dart';

/// Singleton transfer engine, and the app's single source of live queue state.
///
/// Bytes really move: each task streams to `<name>.part`, reports progress off
/// the socket, and is renamed into the library only once the body is complete.
/// The queue is persisted, so killing the app mid-download leaves a partial
/// file that the next launch can resume with a Range request.
class DownloadService extends GetxService {
  static final DownloadService _instance = DownloadService._internal();
  factory DownloadService() => _instance;
  DownloadService._internal();

  final HttpService _http = HttpService();
  final FileService _files = FileService();
  final StorageService _storage = StorageService();
  final LibraryService _library = LibraryService();
  final MediaService _media = MediaService();
  final ThumbnailService _thumbnails = ThumbnailService();
  final ExportService _export = ExportService();
  final YtDlpService _ytdlp = YtDlpService();
  final Uuid _uuid = const Uuid();

  final RxList<DownloadTask> queue = <DownloadTask>[].obs;

  /// Bytes per second for the task in flight, smoothed over the last second.
  final RxDouble speed = 0.0.obs;

  /// Something worth telling the user, raised from a background transfer.
  /// The app layer watches this and surfaces it; the service stays UI-free.
  final RxnString notice = RxnString();

  /// Set when a notice is a problem rather than a result.
  final RxBool noticeIsError = false.obs;

  final Map<String, CancelToken> _cancelTokens = {};

  /// Tasks currently being fetched by yt-dlp, which cancels by process id
  /// rather than by token.
  final Set<String> _ytdlpTasks = {};
  StreamSubscription<dynamic>? _ytdlpProgress;
  String? _activeId;
  int _lastBytes = 0;
  DateTime _lastSample = DateTime.now();

  Future<DownloadService> init() async {
    queue.assignAll(
      _storage
          .readRecords(StorageService.queueKey)
          .map(DownloadTask.fromJson)
          .toList(),
    );
    _pump();
    return this;
  }

  // ---- Derived state the UI reads ----

  int get completedCount => queue.where((t) => t.isDone).length;

  bool get hasActiveTransfer => queue.any((t) => t.isRunning);

  bool get isEmpty => queue.isEmpty;

  /// '2/4 done · 3.2 MB/s' — the rate only appears while something is moving.
  String get summary {
    if (queue.isEmpty) return 'nothing queued';
    final done = '$completedCount/${queue.length} done';
    if (!hasActiveTransfer || speed.value <= 0) return done;
    return '$done · ${Formatters.rate(speed.value)}';
  }

  // ---- Queue mutations ----

  /// Start a resolved link. New work goes to the top of the queue.
  Future<DownloadTask> enqueue(
    DetectedMedia media,
    MediaRendition rendition,
  ) async {
    final extension = UrlUtils.extensionFor(
      rendition.kind,
      rendition.mimeType,
      Uri.parse(rendition.url).path,
    );
    final source = _media.forUrl(media.pageUrl);

    final task = DownloadTask(
      id: _uuid.v4(),
      // yt-dlp resolves the streams itself, so it needs the page link.
      url: rendition.needsYtDlp ? media.pageUrl : rendition.url,
      title: media.title,
      source: media.source,
      quality: rendition.label,
      kind: rendition.kind,
      savePath: _files.reservePath(media.title, rendition.kind, extension),
      createdAt: DateTime.now(),
      headers: rendition.headers,
      pageUrl: media.pageUrl,
      thumb: source.thumb.map((c) => c.toARGB32()).toList(),
      totalBytes: rendition.sizeBytes ?? 0,
      formatSelector: rendition.formatSelector,
      extractAudio: rendition.extractAudio,
    );

    queue.insert(0, task);
    await _persist();
    _pump();
    return task;
  }

  void pause(DownloadTask task) {
    // yt-dlp has no pause; the queue hides the control for those tasks.
    if (!task.canPause) return;
    if (!task.isRunning && !task.isQueued) return;
    _cancelTokens.remove(task.id)?.cancel('paused');
    _update(task.id, (t) => t.copyWith(status: DownloadStatus.paused));
    if (_activeId == task.id) _activeId = null;
    _pump();
  }

  void resume(DownloadTask task) {
    if (!task.isPaused && !task.isFailed) return;
    _update(
      task.id,
      (t) => t.copyWith(status: DownloadStatus.queued, clearError: true),
    );
    _pump();
  }

  /// Stop and forget. The partial file goes with it.
  Future<void> cancel(DownloadTask task) async {
    if (_ytdlpTasks.remove(task.id)) await _ytdlp.cancel(task.id);
    _cancelTokens.remove(task.id)?.cancel('canceled');
    if (_activeId == task.id) _activeId = null;
    await _files.delete(task.partPath);
    queue.removeWhere((t) => t.id == task.id);
    await _persist();
    _pump();
  }

  /// Clear finished rows without touching the saved files.
  Future<void> clearCompleted() async {
    queue.removeWhere((t) => t.isDone);
    await _persist();
  }

  // ---- Engine ----

  /// Start the next queued task if nothing is in flight.
  void _pump() {
    if (_activeId != null) return;
    final next = queue.firstWhereOrNull((t) => t.isQueued);
    if (next == null) {
      speed.value = 0;
      return;
    }
    _activeId = next.id;
    unawaited(_run(next));
  }

  Future<void> _run(DownloadTask task) async {
    if (task.needsYtDlp) return _runYtDlp(task);
    final token = CancelToken();
    _cancelTokens[task.id] = token;

    // Pick up where a previous attempt stopped, if the server allows it.
    final partial = File(task.partPath);
    final alreadyHave = await partial.exists() ? await partial.length() : 0;

    _lastBytes = alreadyHave;
    _lastSample = DateTime.now();
    _update(
      task.id,
      (t) => t.copyWith(
        status: DownloadStatus.running,
        receivedBytes: alreadyHave,
        clearError: true,
      ),
    );

    try {
      final response = await _http.client.download(
        task.url,
        task.partPath,
        cancelToken: token,
        deleteOnError: false,
        options: Options(
          headers: {
            ...task.headers,
            if (alreadyHave > 0) 'Range': 'bytes=$alreadyHave-',
          },
          responseType: ResponseType.stream,
        ),
        onReceiveProgress: (received, total) => _onProgress(
          task.id,
          alreadyHave + received,
          total > 0 ? alreadyHave + total : 0,
        ),
      );

      final status = response.statusCode ?? 0;
      if (status >= 400) {
        throw DioException.badResponse(
          statusCode: status,
          requestOptions: response.requestOptions,
          response: response,
        );
      }

      await _finish(task);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return; // pause/cancel already updated state
      _fail(task.id, _describe(e));
    } on FileSystemException catch (e) {
      _fail(task.id, 'Could not write the file: ${e.osError?.message ?? ''}');
    } finally {
      _cancelTokens.remove(task.id);
      if (_activeId == task.id) _activeId = null;
      speed.value = 0;
      _pump();
    }
  }

  /// Hand the whole transfer to yt-dlp: it picks the streams, fetches them and
  /// muxes the result, reporting a percentage as it goes.
  Future<void> _runYtDlp(DownloadTask task) async {
    _ytdlpTasks.add(task.id);
    _listenToYtDlp();

    _update(
      task.id,
      (t) => t.copyWith(
        status: DownloadStatus.running,
        reportedProgress: 0,
        clearError: true,
      ),
    );

    try {
      final result = await _ytdlp.download(
        url: task.url,
        directory: _files.mediaDir.path,
        processId: task.id,
        format: task.formatSelector,
        audioOnly: task.extractAudio,
      );

      if (result.status != OperationStatus.success) {
        _fail(
          task.id,
          result.status == OperationStatus.cancelled
              ? 'Download cancelled.'
              : result.errorMessage ?? 'That download could not be fetched.',
        );
        return;
      }

      final path = result.outputPath;
      if (path == null || !await File(path).exists()) {
        _fail(task.id, 'The download finished but wrote no file.');
        return;
      }

      // yt-dlp names the file from the page title, so the task adopts the
      // path it actually produced.
      await _finishAt(task.copyWith(savePath: path), path);
    } on Exception catch (e) {
      _fail(task.id, e);
    } finally {
      _ytdlpTasks.remove(task.id);
      if (_activeId == task.id) _activeId = null;
      _pump();
    }
  }

  /// One subscription serves every yt-dlp task; events carry the task id.
  void _listenToYtDlp() {
    _ytdlpProgress ??= _ytdlp.onProgress.listen((event) {
      if (!_ytdlpTasks.contains(event.processId)) return;
      _update(
        event.processId,
        (t) => t.copyWith(reportedProgress: event.progressFraction),
      );
    });
  }

  void _onProgress(String id, int received, int total) {
    final now = DateTime.now();
    final elapsed = now.difference(_lastSample).inMilliseconds;
    if (elapsed >= 500) {
      speed.value = (received - _lastBytes) * 1000 / elapsed;
      _lastBytes = received;
      _lastSample = now;
    }
    _update(
      id,
      (t) => t.copyWith(
        receivedBytes: received,
        totalBytes: total > 0 ? total : t.totalBytes,
      ),
    );
  }

  /// Rename the completed part into place and hand it to the library.
  Future<void> _finish(DownloadTask task) async {
    final part = File(task.partPath);
    if (!await part.exists()) {
      _fail(task.id, 'The download finished but the file is missing.');
      return;
    }

    final size = await part.length();
    if (size == 0) {
      await part.delete();
      _fail(task.id, 'That link returned an empty file.');
      return;
    }

    await _files.move(task.partPath, task.savePath);
    await _finishAt(task, task.savePath);
  }

  /// Register a completed file, wherever the engine put it.
  Future<void> _finishAt(DownloadTask task, String path) async {
    final size = await File(path).length();
    _update(
      task.id,
      (t) => t.copyWith(
        savePath: path,
        status: DownloadStatus.completed,
        receivedBytes: size,
        totalBytes: size,
        reportedProgress: 1,
      ),
    );

    final source = _media.forTag(task.source);
    final poster = await _thumbnails.posterFor(path, task.kind);

    await _library.add(
      LibraryItem(
        path: path,
        title: task.title,
        kind: task.kind,
        sizeBytes: size,
        savedAt: DateTime.now(),
        source: task.source,
        sourceMono: source.mono,
        posterPath: poster,
        thumb: task.thumb,
      ),
    );

    await _copyToGallery(task.copyWith(savePath: path));
  }

  /// Put the file where the user expects to find it. This is also the only
  /// moment Siphon needs a system permission, so the prompt appears here —
  /// after a download the user asked for, not at launch out of nowhere.
  Future<void> _copyToGallery(DownloadTask task) async {
    if (!_storage.getAutoSaveGallery()) return;
    if (task.kind != MediaKind.video && task.kind != MediaKind.photo) return;

    final error = await _export.saveToGallery(task.savePath, task.kind);
    noticeIsError.value = error != null;
    notice.value = error ?? '${task.title} saved to your gallery.';
  }

  /// Every failure lands here, so this is where engine noise stops: what the
  /// card shows is one short line, never a yt-dlp transcript.
  void _fail(String id, Object? reason) => _update(
    id,
    (t) => t.copyWith(
      status: DownloadStatus.failed,
      error: ErrorText.humanize(reason, fallback: 'The download failed.'),
    ),
  );

  void _update(String id, DownloadTask Function(DownloadTask) transform) {
    final index = queue.indexWhere((t) => t.id == id);
    if (index < 0) return;
    queue[index] = transform(queue[index]);
    unawaited(_persist());
  }

  Future<void> _persist() => _storage.writeRecords(
    StorageService.queueKey,
    queue.map((t) => t.toJson()).toList(),
  );

  static String _describe(DioException e) {
    final status = e.response?.statusCode;
    if (status == 403 || status == 401) {
      return 'The server refused this download (HTTP $status).';
    }
    if (status == 404) return 'That file is no longer there.';
    if (status != null && status >= 400) return 'The server returned $status.';
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout => 'The connection stalled.',
      DioExceptionType.connectionError => 'Lost the connection.',
      _ => 'The download failed.',
    };
  }

  @override
  void onClose() {
    _ytdlpProgress?.cancel();
    _ytdlpProgress = null;
    for (final token in _cancelTokens.values) {
      token.cancel('closing');
    }
    _cancelTokens.clear();
    super.onClose();
  }
}
