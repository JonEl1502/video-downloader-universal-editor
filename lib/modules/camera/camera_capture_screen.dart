import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/services/screen_awake.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/app_notice.dart';
import '../../app/widgets/empty_state.dart';
import '../../app/widgets/tappable.dart';
import '../../core/services/file_service.dart';
import '../../core/services/library_service.dart';
import '../../core/services/thumbnail_service.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/url_utils.dart';
import '../../data/models/library_item.dart';

/// Record a clip to drop into an edit — a reaction cam, a piece to camera, a
/// second angle.
///
/// The recording is filed in the library like any other source, which is what
/// lets it be used as a panel, floated as a picture-in-picture, or kept for
/// later rather than being trapped inside one project.
class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({super.key});

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen> {
  final FileService _files = FileService();
  final ThumbnailService _thumbnails = ThumbnailService();

  List<CameraDescription> _cameras = const [];
  CameraController? _controller;

  int _index = 0;
  bool _recording = false;
  bool _busy = false;

  /// Dropped to false and retried if the microphone turns out to be
  /// unavailable — a silent clip beats no clip.
  bool _withAudio = true;

  /// Guards against a second open landing while the first is still running:
  /// the loser disposes the winner's controller and the camera closes the
  /// instant it opened.
  bool _opening = false;

  /// Set only when the camera itself cannot start. Recording problems are
  /// reported without tearing down a working preview.
  String? _error;

  Duration _elapsed = Duration.zero;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // A recording that puts the screen to sleep is a recording of nothing.
    ScreenAwake().acquire();
    _bootstrap();
  }

  /// Find the cameras and open one.
  Future<void> _bootstrap() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _error = 'This device has no camera available.');
        return;
      }
      // Front by default: this is for reaction clips and pieces to camera,
      // which are the overwhelming majority of what gets recorded in here.
      final front = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      await _open(front >= 0 ? front : 0);
    } on CameraException catch (e) {
      // Denied permission arrives here too, which is the common case.
      setState(() => _error = e.description ?? 'The camera could not start.');
    }
  }

  Future<void> _open(int index) async {
    if (_opening) return;
    _opening = true;

    final previous = _controller;
    final controller = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: _withAudio,
    );

    try {
      await controller.initialize();
    } on CameraException catch (e) {
      _opening = false;
      await controller.dispose();
      setState(() => _error = e.description ?? 'The camera could not start.');
      return;
    }

    // Swap only once the new one is live, so the preview never blanks.
    if (!mounted) {
      _opening = false;
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _index = index;
      _error = null;
    });
    await previous?.dispose();
    _opening = false;
  }

  Future<void> _flip() async {
    if (_cameras.length < 2 || _recording || _busy) return;
    setState(() => _busy = true);
    await _open((_index + 1) % _cameras.length);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleRecording() async {
    if (_controller == null || _busy) return;

    setState(() => _busy = true);
    try {
      if (_recording) {
        await _stopRecording();
      } else {
        await _startRecording();
      }
    } catch (e) {
      // Deliberately broad, and deliberately loud. A record button that does
      // nothing and says nothing is the worst possible failure here.
      _ticker?.cancel();
      if (mounted) setState(() => _recording = false);
      AppNotice.show(
        ErrorText.humanize(e, fallback: 'Could not record that clip.'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRecording() async {
    try {
      await _controller!.startVideoRecording();
    } on CameraException catch (e) {
      // A refused microphone is the usual cause. Reopen without audio and
      // carry on rather than failing the whole recording.
      if (!_withAudio) rethrow;
      if (!_isAudioProblem(e)) rethrow;

      _withAudio = false;
      await _open(_index);
      await _controller?.startVideoRecording();
      AppNotice.show('Recording without sound — no microphone access.');
    }

    _elapsed = Duration.zero;
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() => _elapsed += const Duration(seconds: 1)),
    );
    if (mounted) setState(() => _recording = true);
  }

  Future<void> _stopRecording() async {
    final file = await _controller!.stopVideoRecording();
    _ticker?.cancel();
    if (mounted) setState(() => _recording = false);
    await _save(file);
  }

  static bool _isAudioProblem(CameraException e) {
    final text = '${e.code} ${e.description ?? ''}'.toLowerCase();
    return text.contains('audio') ||
        text.contains('microphone') ||
        text.contains('record_audio') ||
        text.contains('permission');
  }

  /// Move the clip out of the camera's temporary directory and into the
  /// library, then hand it back to whoever asked for it.
  Future<void> _save(XFile file) async {
    final stamp = Formatters.timecode(_elapsed).replaceAll(':', '-');
    final path = _files.reservePath('Camera $stamp', MediaKind.video, '.mp4');
    await _files.move(file.path, path);

    final saved = File(path);
    final item = LibraryItem(
      path: path,
      title: 'Camera $stamp',
      kind: MediaKind.video,
      sizeBytes: await saved.length(),
      savedAt: DateTime.now(),
      source: 'CAMERA',
      sourceMono: '●',
      durationSeconds: _elapsed.inSeconds,
      posterPath: await _thumbnails.posterFor(path, MediaKind.video),
    );

    await LibraryService().add(item);
    if (mounted) Get.back<LibraryItem>(result: item);
  }

  @override
  void dispose() {
    ScreenAwake().release();
    _ticker?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: EmptyState(
                    title: 'Camera unavailable',
                    body: _error!,
                    actionLabel: 'Back',
                    onAction: Get.back<void>,
                  ),
                ),
              )
            else if (controller == null || !controller.value.isInitialized)
              Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: AppColors.textDim3,
                  ),
                ),
              )
            else
              Positioned.fill(
                child: FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: controller.value.previewSize?.height ?? 720,
                    height: controller.value.previewSize?.width ?? 1280,
                    child: CameraPreview(controller),
                  ),
                ),
              ),

            Positioned(
              left: 12,
              top: 8,
              child: Tappable(
                onTap: _recording ? null : Get.back<void>,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.mediaScrim,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Cancel',
                    style: AppTextStyles.sans(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: AppColors.mediaChipText,
                    ),
                  ),
                ),
              ),
            ),

            if (_recording)
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.mediaScrim,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFF58F8F),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          Formatters.timecode(_elapsed),
                          style: AppTextStyles.mono(
                            size: 11,
                            weight: FontWeight.w700,
                            color: AppColors.mediaChipText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            if (_error == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 26,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 64,
                      child: _cameras.length > 1 && !_recording
                          ? Center(
                              child: Tappable(
                                onTap: _flip,
                                child: const Icon(
                                  Icons.flip_camera_ios_outlined,
                                  size: 26,
                                  color: AppColors.mediaChipText,
                                ),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 30),
                    Tappable(
                      onTap: _toggleRecording,
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.mediaChipText,
                            width: 3,
                          ),
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: _recording ? 26 : 54,
                            height: _recording ? 26 : 54,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF58F8F),
                              borderRadius: BorderRadius.circular(
                                _recording ? 6 : 999,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 30),
                    const SizedBox(width: 64),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
