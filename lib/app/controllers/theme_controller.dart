import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/services/storage_service.dart';
import '../theme/app_colors.dart';

/// Every screen is twinned — near-black chassis or paper-white — and the
/// accent inverts with it. This controller owns that switch.
class ThemeController extends GetxController {
  final StorageService _storage = StorageService();

  final Rx<ThemeMode> themeMode = ThemeMode.dark.obs;

  bool get isDarkMode => themeMode.value == ThemeMode.dark;

  @override
  void onInit() {
    super.onInit();
    final saved = _storage.getThemeMode();
    if (saved != null) {
      themeMode.value = saved == 'light' ? ThemeMode.light : ThemeMode.dark;
    }
    // Paint the tokens before the first build — no rebuild needed yet.
    AppColors.applyTheme(isDark: isDarkMode);
  }

  void toggleTheme() => _apply(isDark: !isDarkMode);

  void setDarkTheme() => _apply(isDark: true);
  void setLightTheme() => _apply(isDark: false);

  /// Swap the reactive AppColors tokens, flip GetMaterialApp's active
  /// ThemeData, then force a full rebuild — most widgets read AppColors
  /// directly rather than Theme.of(context).
  void _apply({required bool isDark}) {
    themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
    AppColors.applyTheme(isDark: isDark);
    _storage.saveThemeMode(isDark ? 'dark' : 'light');
    Get.changeThemeMode(themeMode.value);
    Get.forceAppUpdate();
  }
}
