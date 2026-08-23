import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/edit_project.dart';
import 'file_service.dart';

/// Draws everything that sits on top of the footage — the text layer, a picked
/// image, and the free-tier watermark — into one transparent PNG the size of
/// the export canvas.
///
/// Doing it here rather than with FFmpeg's drawtext means the burned-in layers
/// use the app's own typeface and land exactly where the preview showed them,
/// and it works on encoder builds without freetype.
class OverlayRenderer {
  static final OverlayRenderer _instance = OverlayRenderer._internal();
  factory OverlayRenderer() => _instance;
  OverlayRenderer._internal();

  final FileService _files = FileService();

  /// Text size at scale 1, as a fraction of canvas width. Tuned so the preview
  /// on a 402pt-wide phone and a 1080-wide export read the same.
  static const double _baseTextRatio = 0.052;

  /// Returns a PNG path, or null when there is nothing to draw.
  Future<String?> render({
    required int width,
    required int height,
    required EditProject project,
    bool watermark = false,
  }) async {
    if (!project.hasText && !project.hasImage && !watermark) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );

    // Image first: text should read on top of whatever was placed.
    if (project.hasImage) {
      await _paintImage(canvas, width, height, project);
    }
    if (project.hasText) {
      _paintText(canvas, width, height, project);
    }
    if (watermark) {
      _paintWatermark(canvas, width);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    if (data == null) return null;

    final path = _files.workPath(
      'overlay_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await File(path).writeAsBytes(data.buffer.asUint8List(), flush: true);
    return path;
  }

  /// The text layer, centred on the point the user dragged it to.
  void _paintText(Canvas canvas, int width, int height, EditProject project) {
    final painter = textPainterFor(
      project.overlayText!,
      canvasWidth: width.toDouble(),
      scale: project.textScale,
    )..layout(maxWidth: width * 0.86);

    painter.paint(
      canvas,
      Offset(
        project.textX * width - painter.width / 2,
        project.textY * height - painter.height / 2,
      ),
    );
  }

  /// Shared with the preview so what is drawn here matches what was shown.
  static TextPainter textPainterFor(
    String text, {
    required double canvasWidth,
    required double scale,
  }) {
    final fontSize = canvasWidth * _baseTextRatio * scale;
    return TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 4,
      text: TextSpan(
        text: text,
        style: GoogleFonts.instrumentSans(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: -fontSize * 0.016,
          color: Colors.white,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: fontSize,
              offset: Offset(0, fontSize * 0.1),
            ),
          ],
        ),
      ),
    );
  }

  /// The picked image, scaled to a fraction of the canvas and centred on its
  /// own drag point. Aspect ratio is preserved.
  Future<void> _paintImage(
    Canvas canvas,
    int width,
    int height,
    EditProject project,
  ) async {
    final file = File(project.overlayImagePath!);
    if (!await file.exists()) return;

    final ui.Image image;
    try {
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      image = (await codec.getNextFrame()).image;
    } on Exception {
      // A file the decoder will not open just does not get drawn.
      return;
    }

    final drawWidth = width * project.imageScale;
    final drawHeight = drawWidth * image.height / image.width;
    final rect = Rect.fromCenter(
      center: Offset(project.imageX * width, project.imageY * height),
      width: drawWidth,
      height: drawHeight,
    );

    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.high,
    );
    image.dispose();
  }

  /// Same chip the preview shows on the free tier, top-right.
  void _paintWatermark(Canvas canvas, int width) {
    final fontSize = width * 0.024;
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: 'SIPHON FREE',
        style: GoogleFonts.jetBrainsMono(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.6),
        ),
      ),
    )..layout();

    final padH = fontSize * 0.75;
    final padV = fontSize * 0.45;
    final margin = width * 0.025;
    final box = Rect.fromLTWH(
      width - margin - painter.width - padH * 2,
      margin,
      painter.width + padH * 2,
      painter.height + padV * 2,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(fontSize * 0.5)),
      Paint()..color = const Color(0xFF08080A).withValues(alpha: 0.55),
    );
    painter.paint(canvas, Offset(box.left + padH, box.top + padV));
  }
}
