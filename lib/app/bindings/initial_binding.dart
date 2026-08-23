import 'package:get/get.dart';

import '../../core/services/download_service.dart';
import '../../core/services/file_service.dart';
import '../../core/services/http_service.dart';
import '../../core/services/library_service.dart';
import '../../core/services/project_service.dart';
import '../../core/services/storage_service.dart';
import '../../modules/shell/shell_controller.dart';
import '../controllers/session_controller.dart';
import '../controllers/theme_controller.dart';
import '../widgets/app_notice.dart';

/// Global services and controllers. Everything here is permanent: the queue
/// keeps transferring while you are in the editor, and the theme, library and
/// Pro flag outlive any single route.
class InitialBinding extends Bindings {
  @override
  void dependencies() {
    Get.put(ThemeController(), permanent: true);
    Get.put(SessionController(), permanent: true);
    Get.put(ShellController(), permanent: true);

    // Transfers finish in the background, on whatever tab is showing. This is
    // where their news reaches the surface.
    final downloads = Get.find<DownloadService>();
    ever<String?>(downloads.notice, (message) {
      if (message == null) return;
      AppNotice.show(message, isError: downloads.noticeIsError.value);
      downloads.notice.value = null;
    });
  }

  /// Singleton services, brought up in dependency order before the first
  /// frame: storage and directories first, then the library index that reads
  /// them, then the download engine that writes to both.
  static Future<void> services() async {
    await StorageService().init();
    HttpService().init();

    final files = FileService();
    await files.init();
    // Anything left in the scratch directory belongs to a render that died.
    await files.clearWork();

    await Get.putAsync(() => LibraryService().init(), permanent: true);
    await Get.putAsync(() => ProjectService().init(), permanent: true);
    await Get.putAsync(() => DownloadService().init(), permanent: true);
  }
}
