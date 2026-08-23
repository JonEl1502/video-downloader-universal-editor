import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';
import 'size_bar.dart';

/// One action on whatever is in hand.
class InspectorAction {
  const InspectorAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = ActionTone.normal,
  });

  final IconData icon;

  /// Two words at most. The icon carries the meaning; the word settles it.
  final String label;

  final VoidCallback onTap;
  final ActionTone tone;
}

/// How loudly an action should present itself.
enum ActionTone {
  normal,

  /// The one thing you are most likely to do next.
  primary,

  /// Takes something away.
  danger,
}

/// The control surface for whatever is in hand.
///
/// A piece cut from several videos, stills and beds has far more verbs than a
/// single clip does, and a wall of word-chips for them is both ugly and slow
/// to read — you scan a paragraph to find one control. This says what is
/// selected on one line, lays the verbs out as a scrolling strip of small
/// icons, and gives the one continuous control that matters to the current
/// selection its own bar underneath. Nothing is a full-width card and nothing
/// is padded out to fill space.
class InspectorBar extends StatelessWidget {
  const InspectorBar({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.onClear,
    this.level,
    this.size,
  });

  final IconData icon;

  /// What is in hand — 'CLIP 2', 'FLOATING', 'THE PIECE'.
  final String title;

  /// Its measurements, in mono: '0:08 · sunset.mp4'.
  final String subtitle;

  final List<InspectorAction> actions;

  /// Put it down. Absent when nothing is held.
  final VoidCallback? onClear;

  /// The level of whatever is in hand, when it has one.
  final SizeBar? level;

  /// Its size on the canvas, when it has one.
  final SizeBar? size;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: AppColors.selection),
            const SizedBox(width: 5),
            Text(
              title.toUpperCase(),
              style: AppTextStyles.mono(
                size: 9,
                weight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.mono(size: 9, color: AppColors.textGhost),
              ),
            ),
            if (onClear != null)
              Tappable(
                onTap: onClear,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.close, size: 13, color: AppColors.textDim3),
                ),
              ),
          ],
        ),
        if (level != null) ...[const SizedBox(height: 6), level!],
        if (size != null) ...[const SizedBox(height: 6), size!],
        const SizedBox(height: 7),
        // Scrolls rather than wraps: a second row of verbs costs the preview
        // its height, and the ones past the edge are always the rarer ones.
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: actions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 5),
            itemBuilder: (context, i) => _Action(action: actions[i]),
          ),
        ),
      ],
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.action});

  final InspectorAction action;

  @override
  Widget build(BuildContext context) {
    final (fill, line, ink) = switch (action.tone) {
      ActionTone.primary => (
        AppColors.accent,
        AppColors.accent,
        AppColors.onAccent,
      ),
      // Recessive on purpose. A destructive verb should be findable and
      // never the brightest thing in the strip.
      ActionTone.danger => (
        Colors.transparent,
        AppColors.hairline,
        AppColors.textGhost,
      ),
      ActionTone.normal => (AppColors.soft, AppColors.line, AppColors.textDim3),
    };

    return Tappable(
      onTap: action.onTap,
      child: Container(
        width: 46,
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: line),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(action.icon, size: 14, color: ink),
            const SizedBox(height: 3),
            Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              textAlign: TextAlign.center,
              style: AppTextStyles.sans(
                size: 8,
                weight: FontWeight.w600,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
