import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app/routes.dart';
import '../theme/colors.dart';
import '../theme/text.dart';
import 'ink_icons.dart';
import 'toy_button.dart';

/// Header for full-screen pages opened from the Backpack: a close × on the
/// left and a centered title, with optional Tibetan underneath.
class ActivityHeader extends StatelessWidget {
  const ActivityHeader({
    super.key,
    required this.title,
    this.tibetan,
    this.trailing,
  });

  final String title;

  /// Only ever verified Tibetan (AGENTS.md).
  final String? tibetan;
  final Widget? trailing;

  static void close(BuildContext context) =>
      context.canPop() ? context.pop() : context.go(Routes.backpack);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox.square(
          dimension: 52,
          child: ToyButton(
            semanticLabel: 'Close',
            color: YColors.white,
            circle: true,
            padding: EdgeInsets.zero,
            onPressed: () => close(context),
            child: const InkIcon(InkGlyph.close, size: 28),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              Text(title, style: YText.heading(26), textAlign: TextAlign.center),
              if (tibetan != null && tibetan!.isNotEmpty)
                Text(tibetan!, style: YText.tibetan(18, color: YColors.maroon)),
            ],
          ),
        ),
        SizedBox.square(dimension: 52, child: trailing),
      ],
    );
  }
}
