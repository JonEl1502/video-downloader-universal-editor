import 'package:get/get.dart';

import '../../core/services/storage_service.dart';

/// Session-wide state the whole flow reads: the Pro entitlement, the rendition
/// picked at intake, and the export canvas. Keeping these in one permanent
/// controller is what lets a choice made on the Get tab show up in the queue
/// rows, the editor watermark and the export sheet.
class SessionController extends GetxController {
  final StorageService _storage = StorageService();

  final RxBool isPro = false.obs;

  /// Preferred rendition label. Applied when a resolved link offers a match.
  final RxString quality = '1080p'.obs;

  final RxString ratio = '9:16'.obs;

  /// Copy finished downloads into the camera roll.
  final RxBool autoSaveGallery = true.obs;

  @override
  void onInit() {
    super.onInit();
    isPro.value = _storage.getProActive();
    quality.value = _storage.getQuality() ?? '1080p';
    ratio.value = _storage.getRatio() ?? '9:16';
    autoSaveGallery.value = _storage.getAutoSaveGallery();
  }

  /// Header pill label.
  String get proLabel => isPro.value ? 'PRO' : 'GO PRO';

  /// Free exports carry a burned-in watermark.
  bool get showWatermark => !isPro.value;

  void togglePro() {
    isPro.value = !isPro.value;
    _storage.saveProActive(isPro.value);
  }

  void setQuality(String value) {
    quality.value = value;
    _storage.saveQuality(value);
  }

  void toggleAutoSaveGallery() {
    autoSaveGallery.value = !autoSaveGallery.value;
    _storage.saveAutoSaveGallery(autoSaveGallery.value);
  }

  void setRatio(String value) {
    ratio.value = value;
    _storage.saveRatio(value);
  }
}
