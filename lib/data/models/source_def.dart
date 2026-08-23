import 'package:flutter/material.dart';

/// A platform Siphon recognises. Matching is by host, so a pasted link can be
/// badged and titled before any network call.
class SourceDef {
  const SourceDef({
    required this.name,
    required this.mono,
    required this.badge,
    required this.hosts,
    required this.sampleUrl,
    required this.thumb,
  });

  /// Display name — 'Instagram'.
  final String name;

  /// Two-character monogram for the badge — 'IG'.
  final String mono;

  /// Badge fill, authored for the dark chassis. Pass through
  /// `AppColors.swatch` before painting so off-white flips to ink on light.
  final Color badge;

  /// Hosts that belong to this source, without a leading `www.`.
  final List<String> hosts;

  /// Shown as the field's placeholder when this source is picked.
  final String sampleUrl;

  /// Placeholder gradient for items with no poster. Media stays dark in
  /// both themes.
  final List<Color> thumb;

  bool matches(String host) =>
      hosts.any((h) => host == h || host.endsWith('.$h'));
}

/// Media gradients in the design are `linear-gradient(160deg, a, b)` — a near
/// vertical fall with a slight rightward lean.
LinearGradient mediaGradient(List<Color> stops) => LinearGradient(
  begin: const Alignment(-0.35, -1),
  end: const Alignment(0.35, 1),
  colors: stops,
);
