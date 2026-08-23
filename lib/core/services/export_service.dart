import 'dart:io';

import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/edit_project.dart';
import '../../data/models/library_item.dart';
import '../utils/url_utils.dart';
import 'encoder_service.dart';
import 'file_service.dart';
import 'library_service.dart';
import 'overlay_renderer.dart';

/// What came back from an export.
sealed class ExportOutcome {
  const ExportOutcome();
}

/// A file exists and is ready to hand somewhere.
class ExportReady extends ExportOutcome {
  const ExportReady(this.path, {required this.wasRendered});
  final String path;

  /// False when the edit was a no-op and the original was used as-is.
  final bool wasRendered;
}

class ExportFailed extends ExportOutcome {
  const ExportFailed(this.message, {this.fallbackPath});
  final String message;

  /// The untouched original, offered when rendering was not possible.
  final String? fallbackPath;
}

/// Turns an edit into a file, then hands it to the system: the share sheet,
/// the camera roll, or the Files app.
class ExportService {
  static final ExportService _instance = ExportService._internal();
  factory ExportService() => _instance;
  ExportService._internal();

  final EncoderService _encoder = EncoderService();
  final OverlayRenderer _overlay = OverlayRenderer();
  final FileService _files = FileService();
  final LibraryService _library = LibraryService();

  /// Render [project] and file the result in the library.
  ///
  /// A free export carries the watermark, which is burned in here rather than
  /// drawn over the preview — that is the whole difference Pro buys.
  Future<ExportOutcome> export({
    required EditProject project,
    required LibraryItem source,
    required bool isPro,
    void Function(double progress)? onProgress,
  }) async {
    final needsWatermark = !isPro;
    final hasOverlay = needsWatermark || project.hasText || project.hasImage;

    // Nothing to change and nothing to stamp: the original is the export.
    if (project.isUntouched && !hasOverlay) {
      return ExportReady(source.path, wasRendered: false);
    }

    if (!await _encoder.isAvailable) {
      return ExportFailed(
        'This build has no encoder, so the edit could not be rendered.',
        fallbackPath: source.path,
      );
    }

    final (width, height) = project.canvas;
    final overlayPath = source.kind == MediaKind.audio
        ? null
        : await _overlay.render(
            width: width,
            height: height,
            project: project,
            watermark: needsWatermark,
          );

    final extension = source.kind == MediaKind.audio ? '.m4a' : '.mp4';
    final outputPath = _files.reservePath(
      '${source.title} · edit',
      source.kind,
      extension,
    );

    final result = await _encoder.render(
      project,
      outputPath,
      overlayPath: overlayPath,
      kind: source.kind,
      onProgress: onProgress,
    );

    if (overlayPath != null) await _files.delete(overlayPath);

    return switch (result) {
      EncodeSuccess(:final outputPath) => await _fileResult(
        outputPath,
        source,
        project,
      ),
      EncodeFailure(:final message, :final isUnavailable) => ExportFailed(
        message,
        fallbackPath: isUnavailable ? source.path : null,
      ),
    };
  }

  Future<ExportOutcome> _fileResult(
    String path,
    LibraryItem source,
    EditProject project,
  ) async {
    final file = File(path);
    final size = await file.length();

    await _library.add(
      LibraryItem(
        path: path,
        title: '${source.title} · edit',
        kind: source.kind,
        sizeBytes: size,
        savedAt: DateTime.now(),
        source: source.source,
        sourceMono: source.sourceMono,
        thumb: source.thumb,
        durationSeconds: project.outputDuration.inSeconds,
        isEdited: true,
      ),
    );

    return ExportReady(path, wasRendered: true);
  }

  /// Hand the file to the system share sheet — this is how it reaches Reels,
  /// Shorts, X or anywhere else the user has installed.
  Future<void> share(String path, {String? text}) =>
      SharePlus.instance.share(ShareParams(files: [XFile(path)], text: text));

  /// Save into the camera roll. Returns null on success, or why it failed.
  Future<String?> saveToGallery(String path, MediaKind kind) async {
    try {
      if (!await Gal.hasAccess(toAlbum: true)) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) return 'Siphon needs photo library access to save here.';
      }
      if (kind == MediaKind.photo) {
        await Gal.putImage(path, album: 'Siphon');
      } else {
        await Gal.putVideo(path, album: 'Siphon');
      }
      return null;
    } on GalException catch (e) {
      return e.type.message;
    }
  }

  Future<void> cancel() => _encoder.cancel();
}
