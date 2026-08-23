import 'package:flutter/material.dart';

/// Bare tap target — no ripple, no tint. The design's affordance is the fill
/// and border of the element itself, so Material's overlay would only muddy it.
class Tappable extends StatelessWidget {
  const Tappable({
    super.key,
    required this.child,
    this.onTap,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final HitTestBehavior behavior;

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: onTap, behavior: behavior, child: child);
}
