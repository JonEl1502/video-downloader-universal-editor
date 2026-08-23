import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:sizer/sizer.dart';

import 'app/bindings/initial_binding.dart';
import 'app/controllers/theme_controller.dart';
import 'app/routes/app_pages.dart';
import 'app/theme/app_theme.dart';
import 'modules/get/intake_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await InitialBinding.services();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  runApp(const SiphonApp());
}

class SiphonApp extends StatelessWidget {
  const SiphonApp({super.key});

  @override
  Widget build(BuildContext context) => Sizer(
    builder: (context, orientation, deviceType) => GetMaterialApp(
      title: 'Siphon Studio',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      // Get.forceAppUpdate() on toggle rebuilds this so the active
      // ThemeData flips with the AppColors tokens.
      themeMode: Get.isRegistered<ThemeController>()
          ? Get.find<ThemeController>().themeMode.value
          : ThemeMode.dark,
      initialRoute: AppPages.initial,
      getPages: AppPages.routes,
      initialBinding: InitialBinding(),
      defaultTransition: Transition.cupertino,
      transitionDuration: const Duration(milliseconds: 300),
      builder: (context, child) =>
          _ClipboardWatcher(child: child ?? const SizedBox.shrink()),
    ),
  );
}

/// Neither platform allows polling the clipboard in the background, so the
/// "clipboard watch" the intake promises is really a check at every moment the
/// app comes forward.
class _ClipboardWatcher extends StatefulWidget {
  const _ClipboardWatcher({required this.child});

  final Widget child;

  @override
  State<_ClipboardWatcher> createState() => _ClipboardWatcherState();
}

class _ClipboardWatcherState extends State<_ClipboardWatcher>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!Get.isRegistered<IntakeController>()) return;
    Get.find<IntakeController>().checkClipboard();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
