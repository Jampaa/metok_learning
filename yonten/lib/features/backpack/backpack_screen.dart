import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/tab_visits.dart';
import '../../data/curriculum_providers.dart';
import '../../data/models/word.dart';
import '../../theme/colors.dart';
import '../../theme/motion.dart';
import '../../theme/text.dart';
import '../../widgets/motion_scope.dart';
import '../../widgets/pop_in.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_surface.dart';
import '../../widgets/word_photo.dart';

/// My Backpack (spec §5): the words the child has found, each card showing
/// the child's own photo (D37). (Chest stickers went with the map, D73.)
class BackpackScreen extends ConsumerWidget {
  const BackpackScreen({super.key});

  /// Hand-placed tilts, repeating (spec §5).
  static const tilts = [-1.5, 1.2, 1.0, -1.8];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(wordsProvider).value ?? const <FoundWord>[];
    final visit = ref.watch(tabVisitProvider(1));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 64, 20, 28),
        children: [
          Text('My Backpack', style: YText.heading(34)),
          Text('རྒྱབ་ཁུར།', style: YText.tibetan(22, color: YColors.maroon)),
          const SizedBox(height: 2),
          Text("Words you've found", style: YText.text(16, color: YColors.muted)),
          const SizedBox(height: 18),
          if (words.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text('Your Backpack is empty. Let’s go find something!',
                  textAlign: TextAlign.center, style: YText.label(18)),
            )
          else
            LayoutBuilder(builder: (context, c) {
              const gap = 14.0;
              final w = (c.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap + 4,
                children: [
                  for (final (i, word) in words.indexed)
                    SizedBox(
                      width: w,
                      height: 178,
                      child: PopIn(
                        key: ValueKey('word-${word.id}'),
                        trigger: visit,
                        delay: YMotion.cardStagger * i,
                        from: 0.6,
                        child: WordCard(word: word, tilt: tilts[i % tilts.length]),
                      ),
                    ),
                ],
              );
            }),
          const SizedBox(height: 28),
          ToyButton(
            semanticLabel: 'Find more words',
            label: 'Find more words',
            expand: true,
            onPressed: () => context.push(Routes.scan),
          ),
        ],
      ),
    );
  }
}

/// One found word. Tapping opens its word page (D65), with a small
/// wiggle as it goes.
class WordCard extends StatefulWidget {
  const WordCard({super.key, required this.word, this.tilt = 0});

  final FoundWord word;
  final double tilt;

  @override
  State<WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<WordCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wiggle = AnimationController(
    vsync: this,
    duration: YMotion.answerWiggle,
  );

  @override
  void dispose() {
    _wiggle.dispose();
    super.dispose();
  }

  void _tap() {
    if (!ReducedMotion.of(context)) _wiggle.forward(from: 0);
    context.push(Routes.wordPage(widget.word.id));
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final showTibetan = w.verified && w.tibetan.isNotEmpty;
    return Semantics(
      container: true,
      button: true,
      label: '${w.english}. Open the word',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _tap,
        child: AnimatedBuilder(
          animation: _wiggle,
          builder: (context, child) {
            final wobble = math.sin(_wiggle.value * math.pi * 4) * (1 - _wiggle.value) * 5;
            return Transform.rotate(
              angle: (widget.tilt + wobble) * math.pi / 180,
              child: child,
            );
          },
          child: ToySurface(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, c) => WordPhoto(
                        photoId: w.photoId,
                        imageUrl: w.imageUrl,
                        size: c.maxWidth,
                        radius: 12,
                        semanticLabel: 'Your photo of the ${w.english}',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                if (showTibetan)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(w.tibetan, style: YText.tibetan(30, color: YColors.maroon)),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(w.english, style: YText.label(showTibetan ? 16 : 20)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
