import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../utils/url_utils.dart';

/// Singleton owner of everywhere Siphon writes: saved media, cached posters,
/// and the temporary directory renders are built in.
class FileService {
  static final FileService _instance = FileService._internal();
  factory FileService() => _instance;
  FileService._internal();

  late Directory _media;
  late Directory _posters;
  late Directory _work;

  Directory get mediaDir => _media;
  Directory get posterDir => _posters;
  Directory get workDir => _work;

  Future<FileService> init() async {
    final root = await getApplicationDocumentsDirectory();
    _media = await Directory('${root.path}/Siphon').create(recursive: true);
    _posters = await Directory(
      '${root.path}/Siphon/.posters',
    ).create(recursive: true);

    final cache = await getTemporaryDirectory();
    _work = await Directory(
      '${cache.path}/siphon_work',
    ).create(recursive: true);
    return this;
  }

  /// A free path in the media directory for [title], never overwriting an
  /// existing save — a second copy becomes `name (2).mp4`.
  String reservePath(String title, MediaKind kind, String extension) {
    final base = UrlUtils.sanitizeFileName(title);
    var candidate = '${_media.path}/$base$extension';
    var counter = 2;
    while (File(candidate).existsSync()) {
      candidate = '${_media.path}/$base ($counter)$extension';
      counter++;
    }
    return candidate;
  }

  String workPath(String name) => '${_work.path}/$name';

  String posterPath(String key) => '${_posters.path}/$key.jpg';

  /// Everything currently saved, newest first.
  List<File> listMedia() {
    if (!_media.existsSync()) return [];
    final files = _media
        .listSync()
        .whereType<File>()
        .where((f) => !f.path.endsWith('.part'))
        .where((f) => !f.uri.pathSegments.last.startsWith('.'))
        .toList();
    files.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
    return files;
  }

  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Rename within the same volume; falls back to copy+delete across volumes.
  Future<File> move(String from, String to) async {
    final source = File(from);
    try {
      return await source.rename(to);
    } on FileSystemException {
      final copied = await source.copy(to);
      await source.delete();
      return copied;
    }
  }

  /// Drop everything left behind by an interrupted render.
  Future<void> clearWork() async {
    if (!await _work.exists()) return;
    await for (final entity in _work.list()) {
      try {
        await entity.delete(recursive: true);
      } on FileSystemException {
        // A file still open elsewhere is not worth failing startup over.
      }
    }
  }
}
