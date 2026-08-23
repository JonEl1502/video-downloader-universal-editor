import 'dart:async';
import 'dart:io';

import 'package:extractor/extractor.dart';
import 'package:flutter/services.dart';

import '../utils/error_text.dart';

/// Singleton wrapper around yt-dlp.
///
/// This is the deep extractor: it handles the platforms that publish nothing
/// useful in their own markup, and it downloads and muxes them itself — which
/// matters because YouTube serves video and audio as separate streams that
/// have to be merged, something a plain HTTP downloader cannot do.
///
/// Android only. The plugin declares no iOS side, so every entry point here
/// reports unavailable on other platforms rather than throwing.
class YtDlpService {
  static final YtDlpService _instance = YtDlpService._internal();
  factory YtDlpService() => _instance;
  YtDlpService._internal();

  YoutubeDLFlutter get _client => YoutubeDLFlutter.instance;

  bool? _available;
  Future<bool>? _starting;

  /// Why the last attempt failed. Kept so the intake can say something
  /// specific instead of a shrug — "Unsupported URL" and "the runtime never
  /// started" need very different responses from the user.
  String? lastError;

  /// Whether yt-dlp can run here. Starting it unpacks a runtime, so it is done
  /// once, lazily, on the first link that actually needs it — never at launch.
  Future<bool> get isAvailable {
    if (_available != null) return Future.value(_available);
    return _starting ??= _start();
  }

  Future<bool> _start() async {
    if (!Platform.isAndroid) {
      _available = false;
      return false;
    }
    try {
      final result = await _client.initialize(
        // FFmpeg is what merges the separate streams and makes MP3s.
        enableFFmpeg: true,
        enableAria2c: true,
      );
      _available = result.success;
      if (!result.success) {
        lastError = result.errorMessage ?? 'yt-dlp could not start.';
      }
      return result.success;
    } on MissingPluginException {
      _available = false;
      lastError = 'This build has no yt-dlp support.';
      return false;
    } on PlatformException catch (e) {
      _available = false;
      lastError = e.message ?? 'yt-dlp could not start.';
      return false;
    }
  }

  /// Probe a link. Returns null when yt-dlp cannot read it.
  Future<VideoInfo?> info(String url) async {
    if (!await isAvailable) return null;
    lastError = null;
    try {
      return await _client.getVideoInfo(url);
    } on PlatformException catch (e) {
      lastError = _tidy(e.message);
      return null;
    } catch (e) {
      // Broad on purpose: this crosses a platform channel into Python, and
      // whatever comes back is more useful to the user than silence.
      lastError = _tidy('$e');
      return null;
    }
  }

  /// yt-dlp errors arrive with a lot of scaffolding — a warning paragraph, a
  /// GitHub issue link, an extractor id. Keep one sentence a person can act on.
  static String? _tidy(String? raw) => ErrorText.humanizeOrNull(raw);

  /// Progress for a running download, as a fraction, keyed by process id.
  Stream<DownloadProgress> get onProgress => _client.onProgress;

  Stream<DownloadError> get onError => _client.onError;

  /// Fetch [url] into [directory].
  ///
  /// [format] is a yt-dlp format selector; [audioOnly] extracts an MP3
  /// instead. [processId] is our own task id so progress can be matched back.
  Future<DownloadResult> download({
    required String url,
    required String directory,
    required String processId,
    String? format,
    bool audioOnly = false,
  }) => _client.download(
    DownloadRequest(
      url: url,
      outputPath: directory,
      outputTemplate: '%(title).80s.%(ext)s',
      format: audioOnly ? null : format,
      noPlaylist: true,
      extractAudio: audioOnly,
      audioFormat: audioOnly ? 'mp3' : null,
      audioQuality: audioOnly ? 0 : null,
      embedThumbnail: true,
      embedMetadata: true,
      processId: processId,
    ),
  );

  Future<bool> cancel(String processId) async {
    if (!await isAvailable) return false;
    try {
      return await _client.cancelDownload(processId);
    } on PlatformException {
      return false;
    }
  }

  /// Pull a newer yt-dlp. Extractors break when sites change, so this is how
  /// coverage is repaired without shipping an app update.
  Future<String?> update() async {
    if (!await isAvailable) return 'yt-dlp is not available on this device.';
    try {
      final result = await _client.updateYoutubeDL();
      if (result.status == OperationStatus.success) return null;
      return result.errorMessage ?? 'Update failed.';
    } on PlatformException catch (e) {
      return e.message ?? 'Update failed.';
    }
  }

  Future<VersionInfo?> version() async {
    if (!await isAvailable) return null;
    try {
      return await _client.getVersion();
    } on PlatformException {
      return null;
    }
  }
}
