import 'package:flutter/material.dart';

/// A canvas the timeline can be rendered to.
class ExportPreset {
  const ExportPreset({required this.label, required this.subtitle});

  /// Aspect label — '9:16'.
  final String label;

  /// Where it lands — 'Reels, Shorts, TikTok'.
  final String subtitle;
}

/// A destination on the share row.
class ShareTarget {
  const ShareTarget({
    required this.name,
    required this.mono,
    required this.badge,
  });

  final String name;
  final String mono;

  /// Authored for the dark chassis; pass through `AppColors.swatch`.
  final Color badge;
}
