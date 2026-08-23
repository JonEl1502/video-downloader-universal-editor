import 'package:flutter/material.dart';

import 'media_rendition.dart';

/// A resolved link: what it is, where it came from, and every version of it we
/// could offer.
class DetectedMedia {
  const DetectedMedia({
    required this.pageUrl,
    required this.source,
    required this.title,
    required this.renditions,
    required this.thumb,
    this.durationSeconds,
    this.posterUrl,
  });

  /// The link the user pasted.
  final String pageUrl;

  /// Uppercased source tag — 'INSTAGRAM'.
  final String source;

  final String title;

  /// At least one; the first is the default pick.
  final List<MediaRendition> renditions;

  /// Placeholder gradient used until a poster loads.
  final List<Color> thumb;

  final int? durationSeconds;
  final String? posterUrl;

  /// '00:12 · 8.9 MB' — whichever halves we actually know.
  String metaFor(MediaRendition rendition) {
    final parts = <String>[];
    if (durationSeconds != null && durationSeconds! > 0) {
      final d = Duration(seconds: durationSeconds!);
      parts.add(
        '${d.inMinutes.toString().padLeft(2, '0')}:'
        '${(d.inSeconds % 60).toString().padLeft(2, '0')}',
      );
    }
    if (rendition.isKnownSize) {
      final mb = rendition.sizeBytes! / (1024 * 1024);
      parts.add('${mb.toStringAsFixed(1)} MB');
    }
    return parts.isEmpty ? 'size unknown' : parts.join(' · ');
  }

  MediaRendition renditionFor(String label) => renditions.firstWhere(
    (r) => r.label == label,
    orElse: () => renditions.first,
  );
}
