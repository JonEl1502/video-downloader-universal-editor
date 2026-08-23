import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while something is worth watching.
///
/// The system's idle timer counts touches, not frames, so a video playing
/// untouched for two minutes puts the phone to sleep mid-shot — and in an
/// editor that also means losing the frame you were judging. Held by count
/// rather than by a flag: the editor, its preview and the library player can
/// all want the screen at once, and the last one to let go is the one that
/// releases it.
class ScreenAwake {
  static final ScreenAwake _instance = ScreenAwake._internal();
  factory ScreenAwake() => _instance;
  ScreenAwake._internal();

  int _holds = 0;

  Future<void> acquire() async {
    _holds++;
    if (_holds == 1) await _apply(true);
  }

  Future<void> release() async {
    if (_holds == 0) return;
    _holds--;
    if (_holds == 0) await _apply(false);
  }

  /// Drop every hold — for a screen closing while it still has one out.
  Future<void> releaseAll() async {
    if (_holds == 0) return;
    _holds = 0;
    await _apply(false);
  }

  Future<void> _apply(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } on Exception {
      // A phone that will not hold its screen on is still a phone that plays
      // video; this is a courtesy, not a requirement.
    }
  }
}
