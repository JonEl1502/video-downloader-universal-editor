import 'dart:async';

import 'package:get/get.dart';

import '../../data/models/library_item.dart';
import '../utils/strings.dart';
import '../utils/url_utils.dart';
import 'file_service.dart';
import 'storage_service.dart';
import 'thumbnail_service.dart';

/// Singleton index of what is actually saved on disk.
///
/// The list is the truth about the filesystem: every entry is a file that
/// exists, with a size read off it. Metadata we learned when downloading
/// (source, title, duration) is kept in a sidecar index and re-attached on
/// scan; files that appear by other means still show up, just plainer.
class LibraryService extends GetxService {
  static final LibraryService _instance = LibraryService._internal();
  factory LibraryService() => _instance;
  LibraryService._internal();

  final FileService _files = FileService();
  final StorageService _storage = StorageService();
  final ThumbnailService _thumbnails = ThumbnailService();

  /// Newest first.
  final RxList<LibraryItem> items = <LibraryItem>[].obs;

  final RxBool isScanning = false.obs;

  Future<LibraryService> init() async {
    await refresh();
    return this;
  }

  int get totalBytes => items.fold(0, (sum, item) => sum + item.sizeBytes);

  /// Re-read the media directory and reconcile it with the stored metadata.
  Future<void> refresh() async {
    isScanning.value = true;
    try {
      final known = {
        for (final record in _storage.readRecords(StorageService.libraryKey))
          record['path'] as String: LibraryItem.fromJson(record),
      };

      final found = <LibraryItem>[];
      for (final file in _files.listMedia()) {
        final stat = await file.stat();
        final existing = known[file.path];
        found.add(
          existing?.copyWith() ??
              LibraryItem(
                path: file.path,
                title: Strings.safeTitle(
                  Uri.decodeComponent(file.uri.pathSegments.last).replaceAll(
                    RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false),
                    '',
                  ),
                ),
                kind: UrlUtils.kindFromPath(file.path),
                sizeBytes: stat.size,
                savedAt: stat.modified,
              ),
        );
      }

      items.assignAll(found);
      await _persist();
      // Posters are slow and optional; fill them in behind the list.
      unawaited(_fillPosters());
    } finally {
      isScanning.value = false;
    }
  }

  /// Record a freshly downloaded or rendered file.
  Future<LibraryItem> add(LibraryItem item) async {
    items.removeWhere((existing) => existing.path == item.path);
    items.insert(0, item);
    await _persist();
    unawaited(_fillPoster(item));
    return item;
  }

  Future<void> remove(LibraryItem item) async {
    await _thumbnails.evict(item.path);
    await _files.delete(item.path);
    items.removeWhere((existing) => existing.path == item.path);
    await _persist();
  }

  /// The library filters, applied for real.
  List<LibraryItem> filtered(String filter) => switch (filter) {
    'Video' => items.where((i) => i.kind == MediaKind.video).toList(),
    'Photos' => items.where((i) => i.kind == MediaKind.photo).toList(),
    'Audio' => items.where((i) => i.kind == MediaKind.audio).toList(),
    'Edited' => items.where((i) => i.isEdited).toList(),
    _ => items.toList(),
  };

  int countFor(String filter) => filtered(filter).length;

  Future<void> _fillPosters() async {
    for (final item in List<LibraryItem>.from(items)) {
      if (item.posterPath != null) continue;
      await _fillPoster(item);
    }
  }

  Future<void> _fillPoster(LibraryItem item) async {
    final poster = await _thumbnails.posterFor(item.path, item.kind);
    if (poster == null) return;
    final index = items.indexWhere((i) => i.path == item.path);
    if (index < 0) return;
    items[index] = items[index].copyWith(posterPath: poster);
    await _persist();
  }

  Future<void> _persist() => _storage.writeRecords(
    StorageService.libraryKey,
    items.map((i) => i.toJson()).toList(),
  );
}
