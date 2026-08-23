import 'package:get/get.dart';

import '../export/export_controller.dart';
import 'editor_controller.dart';

class EditorBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<EditorController>(EditorController.new);
    Get.lazyPut<ExportController>(ExportController.new);
  }
}
