import 'package:all_video_downloader/app/theme/app_colors.dart';
import 'package:all_video_downloader/modules/editor/widgets/clip_track.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Blocks laid end to end, each taking an equal share of the piece.
List<ClipView> row(int count) => [
  for (var i = 0; i < count; i++)
    ClipView(
      start: i / count,
      end: (i + 1) / count,
      length: Duration(seconds: 60 ~/ count),
    ),
];

/// Pump the clip track at a realistic phone size.
///
/// These are cheap on purpose. Every layout bug in this widget's predecessor
/// surfaced as a child failing to size — an unbounded box, a null dereference
/// — and the damage then showed up as garbage in the *parents* ("Infinity
/// pixels", NaN offsets), which is hard to read off a device log. Simply
/// rendering it catches that class outright.
Widget harness({
  List<ClipView>? clips,
  int? selectedIndex,
  double playhead = 0.3,
  bool isCutting = false,
  double cutStart = 0,
  double cutEnd = 0,
  void Function(double)? onScrub,
  void Function(int?)? onSelect,
  void Function(int, int)? onReorder,
  void Function(int, bool)? onLift,
  void Function(int, double)? onTrimStart,
  void Function(int, double)? onTrimEnd,
  void Function(double)? onDragCutStart,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 360,
        child: ClipTrack(
          clips: clips ?? row(1),
          playhead: playhead,
          selectedIndex: selectedIndex,
          onSelect: onSelect ?? (_) {},
          onScrub: onScrub ?? (_) {},
          onReorder: onReorder ?? (_, _) {},
          onLift: onLift ?? (_, _) {},
          onTrimStart: onTrimStart ?? (_, _) {},
          onTrimEnd: onTrimEnd ?? (_, _) {},
          onDragCutStart: onDragCutStart ?? (_) {},
          onDragCutEnd: (_) {},
          isCutting: isCutting,
          cutStart: cutStart,
          cutEnd: cutEnd,
          pieceDuration: const Duration(minutes: 1),
        ),
      ),
    ),
  ),
);

void main() {
  setUp(() => AppColors.applyTheme(isDark: true));

  testWidgets('renders one clip without blowing up the layout', (tester) async {
    await tester.pumpWidget(harness());
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders a row of cut pieces', (tester) async {
    await tester.pumpWidget(harness(clips: row(5), selectedIndex: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('survives an empty running order', (tester) async {
    await tester.pumpWidget(harness(clips: const []));
    expect(tester.takeException(), isNull);
  });

  group('selecting', () {
    testWidgets('a tap moves the playhead to where it landed', (tester) async {
      // Placing a cut means aiming at a point inside a clip, so a tap has to
      // mean "go here" and not "go to the top of this block".
      final scrubbed = <double>[];
      await tester.pumpWidget(
        harness(clips: row(4), onScrub: scrubbed.add),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.tapAt(track + const Offset(252, 40));

      expect(scrubbed, isNotEmpty);
      expect(scrubbed.last, closeTo(0.7, 0.01));
    });

    testWidgets('it still moves the playhead when putting a clip down', (
      tester,
    ) async {
      final scrubbed = <double>[];
      await tester.pumpWidget(
        harness(clips: row(4), selectedIndex: 2, onScrub: scrubbed.add),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.tapAt(track + const Offset(252, 40));

      expect(scrubbed.last, closeTo(0.7, 0.01));
    });

    testWidgets('holding picks up the clip under the finger', (tester) async {
      int? picked = -1;
      await tester.pumpWidget(
        harness(clips: row(4), onSelect: (i) => picked = i),
      );

      // Seven tenths across: the third of four blocks.
      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.longPressAt(track + const Offset(252, 40));
      expect(picked, 2);
    });

    testWidgets('a tap never picks anything up', (tester) async {
      final picked = <int?>[];
      await tester.pumpWidget(
        harness(clips: row(4), onSelect: picked.add),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.tapAt(track + const Offset(252, 40));
      expect(picked, everyElement(isNull));
    });

    testWidgets('tapping puts down whatever is in hand', (tester) async {
      int? picked = -1;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          selectedIndex: 2,
          onSelect: (i) => picked = i,
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.tapAt(track + const Offset(252, 40));
      expect(picked, isNull);
    });

    testWidgets('holding a second clip moves the selection to it', (
      tester,
    ) async {
      int? picked = -1;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          selectedIndex: 0,
          onSelect: (i) => picked = i,
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.longPressAt(track + const Offset(252, 40));
      expect(picked, 2);
    });
  });

  group('dragging', () {
    testWidgets('a clip that is not in hand scrubs instead of moving', (
      tester,
    ) async {
      var scrubbed = false;
      var reordered = false;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          onScrub: (_) => scrubbed = true,
          onReorder: (_, _) => reordered = true,
        ),
      );

      final centre = tester.getCenter(find.byType(ClipTrack));
      await tester.dragFrom(centre, const Offset(60, 0));
      await tester.pumpAndSettle();

      expect(scrubbed, isTrue);
      expect(reordered, isFalse);
    });

    testWidgets('holding then dragging carries the clip in one gesture', (
      tester,
    ) async {
      int? from;
      int? to;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          onReorder: (a, b) {
            from = a;
            to = b;
          },
        ),
      );

      // Nothing in hand: the hold is what picks it up, and the same finger
      // carries it without lifting.
      final track = tester.getTopLeft(find.byType(ClipTrack));
      final gesture = await tester.startGesture(track + const Offset(135, 40));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(200, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(from, 1);
      expect(to, 3);
    });

    testWidgets('the clip in hand is reordered sideways', (tester) async {
      int? from;
      int? to;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          selectedIndex: 1,
          onReorder: (a, b) {
            from = a;
            to = b;
          },
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      // Middle of the second block, dragged past the fourth.
      await tester.dragFrom(
        track + const Offset(135, 40),
        const Offset(200, 0),
      );
      await tester.pumpAndSettle();

      expect(from, 1);
      expect(to, 3);
    });

    /// Vertical travel belongs to the page's scroll unless a hold has claimed
    /// the pointer first, so lifting is always hold-then-drag.
    Future<void> holdAndDrag(WidgetTester tester, Offset by) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ClipTrack)),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveBy(by);
      await gesture.up();
      await tester.pumpAndSettle();
    }

    testWidgets('holding then dragging upward lifts it in front', (
      tester,
    ) async {
      int? lifted;
      var above = false;
      await tester.pumpWidget(
        harness(
          clips: row(3),
          selectedIndex: 1,
          onLift: (index, up) {
            lifted = index;
            above = up;
          },
        ),
      );

      await holdAndDrag(tester, const Offset(0, -50));

      expect(lifted, 1);
      expect(above, isTrue);
    });

    testWidgets('holding then dragging downward lifts it behind', (
      tester,
    ) async {
      var above = true;
      await tester.pumpWidget(
        harness(
          clips: row(3),
          selectedIndex: 1,
          onLift: (_, up) => above = up,
        ),
      );

      await holdAndDrag(tester, const Offset(0, 50));

      expect(above, isFalse);
    });

    testWidgets('a plain vertical drag is left for the page to scroll', (
      tester,
    ) async {
      var lifted = false;
      var scrubbed = false;
      await tester.pumpWidget(
        harness(
          clips: row(3),
          selectedIndex: 1,
          onScrub: (_) => scrubbed = true,
          onLift: (_, _) => lifted = true,
        ),
      );

      await tester.dragFrom(
        tester.getCenter(find.byType(ClipTrack)),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();

      expect(lifted, isFalse);
      expect(scrubbed, isFalse);
    });
  });

  group('cutting', () {
    testWidgets('a drag near the left handle moves it, not the playhead', (
      tester,
    ) async {
      var scrubbed = false;
      var draggedStart = false;
      await tester.pumpWidget(
        harness(
          clips: row(1),
          selectedIndex: 0,
          isCutting: true,
          cutStart: 0.2,
          cutEnd: 0.6,
          onScrub: (_) => scrubbed = true,
          onDragCutStart: (_) => draggedStart = true,
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.dragFrom(track + const Offset(72, 40), const Offset(30, 0));
      await tester.pumpAndSettle();

      expect(draggedStart, isTrue);
      expect(scrubbed, isFalse);
    });

    testWidgets('a drag well clear of both handles scrubs', (tester) async {
      var scrubbed = false;
      await tester.pumpWidget(
        harness(
          clips: row(1),
          selectedIndex: 0,
          isCutting: true,
          cutStart: 0.05,
          cutEnd: 0.15,
          onScrub: (_) => scrubbed = true,
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.dragFrom(track + const Offset(320, 40), const Offset(30, 0));
      await tester.pumpAndSettle();

      expect(scrubbed, isTrue);
    });
  });

  group('trimming', () {
    testWidgets('a drag on the end of the clip in hand trims it', (
      tester,
    ) async {
      var trimmed = 0.0;
      await tester.pumpWidget(
        harness(
          clips: row(2),
          selectedIndex: 0,
          onTrimEnd: (_, delta) => trimmed += delta,
        ),
      );

      // The first of two blocks ends halfway across a 360-wide track.
      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.dragFrom(track + const Offset(180, 40), const Offset(40, 0));
      await tester.pumpAndSettle();

      expect(trimmed, closeTo(40 / 360, 0.01));
    });

    testWidgets('the ends of a clip that is not in hand only scrub', (
      tester,
    ) async {
      var trimmed = false;
      var scrubbed = false;
      await tester.pumpWidget(
        harness(
          clips: row(2),
          onTrimStart: (_, _) => trimmed = true,
          onTrimEnd: (_, _) => trimmed = true,
          onScrub: (_) => scrubbed = true,
        ),
      );

      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.dragFrom(track + const Offset(180, 40), const Offset(40, 0));
      await tester.pumpAndSettle();

      expect(trimmed, isFalse);
      expect(scrubbed, isTrue);
    });

    testWidgets('the middle of the clip in hand still carries it', (
      tester,
    ) async {
      int? from;
      await tester.pumpWidget(
        harness(
          clips: row(4),
          selectedIndex: 1,
          onReorder: (a, _) => from = a,
        ),
      );

      // Middle of the second block, clear of both its ends.
      final track = tester.getTopLeft(find.byType(ClipTrack));
      await tester.dragFrom(
        track + const Offset(135, 40),
        const Offset(200, 0),
      );
      await tester.pumpAndSettle();

      expect(from, 1);
    });
  });
}
