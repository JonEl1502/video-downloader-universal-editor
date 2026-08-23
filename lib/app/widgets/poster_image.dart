import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/models/source_def.dart';
import '../theme/app_colors.dart';

/// A real frame grab when we have one, the designed gradient when we do not.
///
/// Footage doesn't invert, so this stays dark in both themes — as do the chips
/// laid over it.
class PosterImage extends StatelessWidget {
  const PosterImage({
    super.key,
    this.posterPath,
    this.gradient = const [],
    this.width,
    this.height,
    this.radius = 10,
    this.child,
    this.padding,
    this.alignment,
  });

  /// Path to a cached poster or, for photos, the media file itself.
  final String? posterPath;

  /// Fallback gradient stops, as ARGB ints.
  final List<int> gradient;

  final double? width;
  final double? height;
  final double radius;
  final Widget? child;
  final EdgeInsets? padding;
  final AlignmentGeometry? alignment;

  static const List<Color> _neutral = [Color(0xFF33343A), Color(0xFF15161A)];

  List<Color> get _stops =>
      gradient.length >= 2 ? gradient.map(Color.new).toList() : _neutral;

  @override
  Widget build(BuildContext context) {
    final poster = posterPath;
    final hasPoster = poster != null && File(poster).existsSync();

    return Container(
      width: width,
      height: height,
      padding: padding,
      alignment: alignment,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: mediaGradient(_stops),
        borderRadius: BorderRadius.circular(radius),
        image: hasPoster
            ? DecorationImage(image: FileImage(File(poster)), fit: BoxFit.cover)
            : null,
      ),
      child: child,
    );
  }
}

/// Small label that sits on top of media — timecode, source tag, duration.
class MediaChip extends StatelessWidget {
  const MediaChip({
    super.key,
    required this.label,
    required this.style,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    this.radius = 6,
    this.background,
  });

  final String label;
  final TextStyle style;
  final EdgeInsets padding;
  final double radius;
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: background ?? AppColors.mediaScrim,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Text(label, style: style),
  );
}
