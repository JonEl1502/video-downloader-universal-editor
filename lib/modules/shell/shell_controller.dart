import 'package:get/get.dart';

/// The three tabs of the app chassis.
enum SiphonTab { get, queue, library }

/// Owns which tab the chassis is showing. Permanent, so returning from the
/// editor lands you back on Library rather than resetting to Get.
class ShellController extends GetxController {
  final Rx<SiphonTab> tab = SiphonTab.get.obs;

  void select(SiphonTab value) => tab.value = value;

  /// Called after a download starts — the design jumps you to the queue so you
  /// can watch it move.
  void showQueue() => tab.value = SiphonTab.queue;

  /// Where the editor returns to.
  void showLibrary() => tab.value = SiphonTab.library;

  /// Back to intake — used by the empty states.
  void showGet() => tab.value = SiphonTab.get;

  String labelFor(SiphonTab value) => switch (value) {
    SiphonTab.get => 'Get',
    SiphonTab.queue => 'Queue',
    SiphonTab.library => 'Library',
  };
}
