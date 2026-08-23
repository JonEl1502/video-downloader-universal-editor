import 'package:get/get.dart';

import '../../app/routes/app_routes.dart';
import '../../app/widgets/app_notice.dart';
import '../../core/services/export_service.dart';
import '../../core/services/library_service.dart';
import '../../core/services/media_service.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/url_utils.dart';
import '../../data/models/library_item.dart';
import '../shell/shell_controller.dart';

/// Saved media, read off the disk. Opening a playable item hands it to the
/// editor; everything else is handled from the item sheet.
class LibraryController extends GetxController {
  final LibraryService _library = Get.find<LibraryService>();
  final ExportService _export = ExportService();
  final ShellController _shell = Get.find<ShellController>();

  final RxString filter = 'All'.obs;

  /// True while a share or save is in flight, so the sheet can show it.
  final RxBool isWorking = false.obs;

  List<String> get filters => MediaService.libraryFilters;

  /// The list after the active filter — the filters really filter.
  List<LibraryItem> get items => _library.filtered(filter.value);

  bool get isEmpty => _library.items.isEmpty;

  bool get isScanning => _library.isScanning.value;

  /// '18 items · 1.4 GB', counted from what is actually on disk.
  String get summary {
    final count = items.length;
    if (count == 0) return _library.items.isEmpty ? 'empty' : 'none here';
    final noun = count == 1 ? 'item' : 'items';
    return '$count $noun · ${Formatters.bytes(_totalBytes)}';
  }

  int get _totalBytes => items.fold(0, (sum, item) => sum + item.sizeBytes);

  /// '1080p · today' is not knowable for an arbitrary file, so the tile shows
  /// what is: size and age.
  String metaFor(LibraryItem item) =>
      '${Formatters.bytes(item.sizeBytes)} · ${Formatters.age(item.savedAt)}';

  String? durationLabelFor(LibraryItem item) {
    final duration = item.duration;
    return duration == null ? null : Formatters.duration(duration);
  }

  void setFilter(String value) => filter.value = value;

  /// Named [rescan] rather than `refresh` so it does not collide with
  /// GetxController's own listener-notifying method.
  Future<void> rescan() => _library.refresh();

  void goToIntake() => _shell.showGet();

  /// Video and audio go to the editor; a photo has nothing to time-edit, so
  /// it opens its sheet instead.
  void open(LibraryItem item) {
    if (item.isPlayable) {
      Get.toNamed(AppRoutes.editor, arguments: item);
      return;
    }
    Get.toNamed(AppRoutes.editor, arguments: item);
  }

  // ---- Item actions ----

  Future<void> share(LibraryItem item) async {
    isWorking.value = true;
    try {
      await _export.share(item.path, text: item.title);
    } finally {
      isWorking.value = false;
    }
  }

  Future<void> saveToGallery(LibraryItem item) async {
    if (item.kind == MediaKind.audio) {
      AppNotice.show('The camera roll only takes photos and video.');
      return;
    }
    isWorking.value = true;
    try {
      final error = await _export.saveToGallery(item.path, item.kind);
      AppNotice.show(
        error ?? 'Saved to your camera roll.',
        isError: error != null,
      );
    } finally {
      isWorking.value = false;
    }
  }

  Future<void> delete(LibraryItem item) async {
    await _library.remove(item);
    AppNotice.show('Deleted ${item.title}.');
  }
}
