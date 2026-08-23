import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/controllers/session_controller.dart';
import '../../app/routes/app_routes.dart';
import '../../app/widgets/app_notice.dart';
import '../../core/services/encoder_service.dart';
import '../../core/services/export_service.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/export_preset.dart';
import '../editor/editor_controller.dart';
import '../shell/shell_controller.dart';

/// The export sheet. Everything it shows is a statement about the real edit:
/// the canvas, whether Pro is on, how long the output will run, and where it
/// is headed once rendered.
class ExportController extends GetxController {
  final SessionController _session = Get.find<SessionController>();
  final ShellController _shell = Get.find<ShellController>();
  final ExportService _export = ExportService();
  final EncoderService _encoder = EncoderService();

  EditorController get _editor => Get.find<EditorController>();

  /// Null until a destination is tapped.
  final RxnString destination = RxnString();

  final RxBool isExporting = false.obs;
  final RxDouble progress = 0.0.obs;

  /// False on builds without an encoder — the sheet then offers the original.
  final RxBool canRender = true.obs;

  static const List<ExportPreset> presets = [
    ExportPreset(label: '9:16', subtitle: 'Reels, Shorts, TikTok'),
    ExportPreset(label: '1:1', subtitle: 'Feed post'),
    ExportPreset(label: '16:9', subtitle: 'YouTube, X'),
  ];

  /// The share sheet is how a file actually reaches these apps, so the first
  /// four all end there; the camera roll is a genuinely different destination.
  static const List<ShareTarget> shareTargets = [
    ShareTarget(name: 'Reels', mono: 'IG', badge: Color(0xFFF0A5C0)),
    ShareTarget(name: 'Shorts', mono: 'YT', badge: Color(0xFFF58F8F)),
    ShareTarget(name: 'X', mono: 'X', badge: Color(0xFFF4F3EF)),
    ShareTarget(name: 'TikTok', mono: 'TT', badge: Color(0xFF7EE8DA)),
    ShareTarget(name: 'Camera roll', mono: '↓', badge: Color(0xFFF4F3EF)),
  ];

  static const String _cameraRoll = 'Camera roll';

  @override
  void onInit() {
    super.onInit();
    _encoder.isAvailable.then((value) => canRender.value = value);
  }

  String get ratio => _session.ratio.value;
  bool get isPro => _session.isPro.value;

  /// '00:18 out · 9:16 · watermarked'
  String get summary {
    final project = _editor.project;
    final parts = <String>[
      if (project.duration > Duration.zero)
        '${Formatters.duration(project.outputDuration)} out',
      ratio,
      isPro ? 'no watermark' : 'watermarked',
    ];
    return parts.join(' · ');
  }

  String get proRowTitle =>
      isPro ? 'Pro active — watermark off' : 'Remove the watermark';

  String get proRowSubtitle => isPro
      ? 'Exports render clean, at the full canvas'
      : r'$4.99/mo · exports render without the corner stamp';

  String get proRowCta => isPro ? 'MANAGE' : 'UNLOCK';

  String get exportCta {
    if (isExporting.value) {
      return progress.value > 0
          ? 'Rendering ${(progress.value * 100).round()}%'
          : 'Rendering…';
    }
    final target = destination.value;
    if (target == _cameraRoll) return 'Export to camera roll';
    if (target != null) return 'Export & share to $target';
    return 'Export $ratio';
  }

  void setRatio(String value) => _session.setRatio(value);
  void setDestination(String value) => destination.value = value;
  void togglePro() => _session.togglePro();

  /// Render, file it in the library, then hand it wherever it is going.
  Future<void> export() async {
    if (isExporting.value) return;

    isExporting.value = true;
    progress.value = 0;

    try {
      final outcome = await _export.export(
        project: _editor.project,
        source: _editor.item,
        isPro: isPro,
        onProgress: (value) => progress.value = value,
      );

      switch (outcome) {
        case ExportReady(:final path, :final wasRendered):
          await _deliver(path);
          AppNotice.show(
            wasRendered
                ? 'Exported and saved to your library.'
                : 'Nothing to render — sent the original.',
          );
          _finish();

        case ExportFailed(:final message, :final fallbackPath):
          if (fallbackPath != null) {
            await _deliver(fallbackPath);
            AppNotice.show(
              '$message Sent the original instead.',
              isError: true,
            );
            _finish();
          } else {
            AppNotice.show(message, isError: true);
          }
      }
    } finally {
      isExporting.value = false;
      progress.value = 0;
    }
  }

  Future<void> _deliver(String path) async {
    if (destination.value == _cameraRoll) {
      final error = await _export.saveToGallery(path, _editor.item.kind);
      if (error != null) AppNotice.show(error, isError: true);
      return;
    }
    await _export.share(path, text: _editor.item.title);
  }

  /// Back to the library, where the export is now waiting.
  ///
  /// Popping by name rather than by count: the sheet can be raised from the
  /// editor or from the review screen sitting on top of it, and counting back
  /// one route lands somewhere different in each case.
  void _finish() {
    if (Get.isBottomSheetOpen ?? false) Get.back<void>();
    _shell.showLibrary();
    Get.until((route) => route.settings.name == AppRoutes.shell);
  }

  Future<void> cancel() async {
    await _export.cancel();
    isExporting.value = false;
  }
}
