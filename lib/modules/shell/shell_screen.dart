import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../get/intake_page.dart';
import '../library/library_page.dart';
import '../queue/queue_page.dart';
import 'shell_controller.dart';
import 'widgets/shell_header.dart';
import 'widgets/shell_nav_bar.dart';

/// The app chassis: header, one scrolling tab, bottom nav.
class ShellScreen extends StatelessWidget {
  const ShellScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = Get.find<ShellController>();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          const SafeArea(bottom: false, child: ShellHeader()),
          Expanded(
            child: Obx(
              () => switch (shell.tab.value) {
                SiphonTab.get => const IntakePage(),
                SiphonTab.queue => const QueuePage(),
                SiphonTab.library => const LibraryPage(),
              },
            ),
          ),
          const ShellNavBar(),
        ],
      ),
    );
  }
}
