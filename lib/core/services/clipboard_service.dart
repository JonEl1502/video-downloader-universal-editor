import 'package:flutter/services.dart';

import '../utils/url_utils.dart';
import 'storage_service.dart';

/// Reads the system clipboard and decides whether it holds a link worth
/// offering. This is the real half of the intake's "clipboard watch": iOS and
/// Android both forbid background clipboard polling, so Siphon checks on
/// launch, on resume, and when the Get tab appears.
class ClipboardService {
  static final ClipboardService _instance = ClipboardService._internal();
  factory ClipboardService() => _instance;
  ClipboardService._internal();

  final StorageService _storage = StorageService();

  /// Whatever text is on the clipboard, or null if it holds none.
  Future<String?> readText() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      return (text == null || text.isEmpty) ? null : text;
    } on PlatformException {
      // Some launchers deny clipboard reads outright.
      return null;
    }
  }

  /// A link on the clipboard, whether or not it has been seen before.
  Future<String?> readLink() async {
    final text = await readText();
    if (text == null) return null;
    return UrlUtils.parse(text)?.toString();
  }

  /// A link we have not already offered — what the intake prompt uses, so
  /// dismissing a suggestion makes it stay dismissed.
  Future<String?> readNewLink() async {
    final link = await readLink();
    if (link == null) return null;
    if (link == _storage.getLastClipboardLink()) return null;
    return link;
  }

  /// Remember a link as offered.
  Future<void> markSeen(String link) => _storage.saveLastClipboardLink(link);

  Future<void> copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));
}
