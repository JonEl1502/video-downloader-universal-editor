import 'package:get/get.dart';

import '../../modules/camera/camera_capture_screen.dart';
import '../../modules/editor/editor_binding.dart';
import '../../modules/editor/editor_page.dart';
import '../../modules/get/intake_binding.dart';
import '../../modules/library/library_binding.dart';
import '../../modules/queue/queue_binding.dart';
import '../../modules/review/review_binding.dart';
import '../../modules/review/review_page.dart';
import '../../modules/shell/shell_screen.dart';
import 'app_routes.dart';

/// Route table.
class AppPages {
  AppPages._();

  static const String initial = AppRoutes.shell;

  static final List<GetPage> routes = [
    GetPage(
      name: AppRoutes.shell,
      page: () => const ShellScreen(),
      // The three tabs live inside one route, so their controllers are bound
      // together when the chassis mounts.
      bindings: [IntakeBinding(), QueueBinding(), LibraryBinding()],
    ),
    GetPage(
      name: AppRoutes.camera,
      page: () => const CameraCaptureScreen(),
      transition: Transition.downToUp,
    ),
    GetPage(
      name: AppRoutes.review,
      page: () => const ReviewPage(),
      binding: ReviewBinding(),
      transition: Transition.cupertino,
    ),
    GetPage(
      name: AppRoutes.editor,
      page: () => const EditorPage(),
      binding: EditorBinding(),
      transition: Transition.cupertino,
    ),
  ];
}
