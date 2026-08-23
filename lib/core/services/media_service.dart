import 'package:flutter/material.dart';

import '../../data/models/source_def.dart';
import '../utils/url_utils.dart';

/// Singleton catalogue of the platforms Siphon recognises. Matching is by host
/// so a pasted link is badged and titled before any request goes out.
class MediaService {
  static final MediaService _instance = MediaService._internal();
  factory MediaService() => _instance;
  MediaService._internal();

  static const List<SourceDef> _sources = [
    SourceDef(
      name: 'X',
      mono: 'X',
      badge: Color(0xFFF4F3EF),
      hosts: ['x.com', 'twitter.com', 't.co'],
      sampleUrl: 'x.com/nasa/status/…',
      thumb: [Color(0xFF3A3F4D), Color(0xFF16181F)],
    ),
    SourceDef(
      name: 'Instagram',
      mono: 'IG',
      badge: Color(0xFFF0A5C0),
      hosts: ['instagram.com', 'cdninstagram.com'],
      sampleUrl: 'instagram.com/reel/…',
      thumb: [Color(0xFF5C4A6E), Color(0xFF20182B)],
    ),
    SourceDef(
      name: 'YouTube',
      mono: 'YT',
      badge: Color(0xFFF58F8F),
      hosts: ['youtube.com', 'youtu.be'],
      sampleUrl: 'youtube.com/shorts/…',
      thumb: [Color(0xFF2F4A4F), Color(0xFF131E21)],
    ),
    SourceDef(
      name: 'Facebook',
      mono: 'FB',
      badge: Color(0xFF8FB4F5),
      hosts: ['facebook.com', 'fb.watch', 'fb.com'],
      sampleUrl: 'facebook.com/watch/?v=…',
      thumb: [Color(0xFF3D4A3A), Color(0xFF171D16)],
    ),
    SourceDef(
      name: 'TikTok',
      mono: 'TT',
      badge: Color(0xFF7EE8DA),
      hosts: ['tiktok.com'],
      sampleUrl: 'tiktok.com/@user/video/…',
      thumb: [Color(0xFF4D4436), Color(0xFF1E1A13)],
    ),
    SourceDef(
      name: 'Threads',
      mono: 'TH',
      badge: Color(0xFFC9B6F5),
      hosts: ['threads.net', 'threads.com'],
      sampleUrl: 'threads.net/@user/post/…',
      thumb: [Color(0xFF3A3550), Color(0xFF17151F)],
    ),
  ];

  /// Anything we do not have a badge for — a bare media URL, a blog, a CDN.
  static const SourceDef genericSource = SourceDef(
    name: 'Link',
    mono: '↓',
    badge: Color(0xFFF4F3EF),
    hosts: [],
    sampleUrl: 'https://…/video.mp4',
    thumb: [Color(0xFF33343A), Color(0xFF15161A)],
  );

  List<SourceDef> get sources => _sources;

  /// Which platform a link belongs to, or [genericSource].
  SourceDef forUrl(String url) {
    final uri = UrlUtils.parse(url);
    if (uri == null) return genericSource;
    return forHost(UrlUtils.host(uri));
  }

  SourceDef forHost(String host) =>
      _sources.firstWhere((s) => s.matches(host), orElse: () => genericSource);

  /// Look a source back up from the tag stored on a task or library item.
  SourceDef forTag(String tag) => _sources.firstWhere(
    (s) => s.name.toUpperCase() == tag.toUpperCase(),
    orElse: () => genericSource,
  );

  static const List<String> libraryFilters = [
    'All',
    'Video',
    'Photos',
    'Audio',
    'Edited',
  ];
}
