import 'dart:convert';

import 'package:get_storage/get_storage.dart';

/// Singleton storage service for preferences and the persisted queue/library
/// indexes.
class StorageService {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  late GetStorage _storage;

  Future<void> init() async {
    await GetStorage.init();
    _storage = GetStorage();
  }

  Future<void> write(String key, dynamic value) => _storage.write(key, value);
  T? read<T>(String key) => _storage.read<T>(key);
  bool hasData(String key) => _storage.hasData(key);
  Future<void> remove(String key) => _storage.remove(key);

  /// Lists of records are stored as JSON text — GetStorage round-trips strings
  /// reliably, where nested maps can come back with the wrong value types.
  List<Map<String, dynamic>> readRecords(String key) {
    final raw = read<String>(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.whereType<Map>().map(Map<String, dynamic>.from).toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> writeRecords(String key, List<Map<String, dynamic>> records) =>
      write(key, jsonEncode(records));

  // Storage keys
  static const String themeKey = 'theme';
  static const String proKey = 'pro_active';
  static const String qualityKey = 'preferred_quality';
  static const String ratioKey = 'export_ratio';
  static const String queueKey = 'download_queue';
  static const String libraryKey = 'library_index';
  static const String projectsKey = 'saved_projects';
  static const String lastClipboardKey = 'last_clipboard_link';
  static const String autoSaveGalleryKey = 'auto_save_gallery';

  /// Theme
  String? getThemeMode() => read<String>(themeKey);
  Future<void> saveThemeMode(String mode) => write(themeKey, mode);

  /// Pro entitlement
  bool getProActive() => read<bool>(proKey) ?? false;
  Future<void> saveProActive(bool value) => write(proKey, value);

  /// Preferred rendition label
  String? getQuality() => read<String>(qualityKey);
  Future<void> saveQuality(String value) => write(qualityKey, value);

  /// Export canvas
  String? getRatio() => read<String>(ratioKey);
  Future<void> saveRatio(String value) => write(ratioKey, value);

  /// Copy finished downloads into the camera roll. On by default — a saver
  /// that hides its files in app-private storage is not much of a saver.
  bool getAutoSaveGallery() => read<bool>(autoSaveGalleryKey) ?? true;
  Future<void> saveAutoSaveGallery(bool value) =>
      write(autoSaveGalleryKey, value);

  /// The last link we offered to paste, so the same one is not offered twice.
  String? getLastClipboardLink() => read<String>(lastClipboardKey);
  Future<void> saveLastClipboardLink(String value) =>
      write(lastClipboardKey, value);
}
