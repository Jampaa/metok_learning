import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/tab_visits.dart';
import '../../data/models/catalog.dart';
import '../../data/word_providers.dart';
import '../../theme/colors.dart';
import '../../theme/motion.dart';
import '../../theme/text.dart';
import '../../widgets/pop_in.dart';
import '../../widgets/toy_button.dart';

/// Gallery (D73): every catalog word, by category (kitchen, animals,
/// colours…). The app opens here. Tapping a category shows its words.
class GalleryScreen extends ConsumerWidget {
  const GalleryScreen({super.key});

  static const _colors = [YColors.skyTint, YColors.yellowTint, YColors.maroonTint, YColors.slateTint];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider).value ?? const <CatalogCategory>[];
    final visit = ref.watch(tabVisitProvider(0));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 64, 20, 28),
        children: [
          Text('Gallery', style: YText.heading(34)),
          const SizedBox(height: 2),
          Text('Pick a group of words', style: YText.text(16, color: YColors.muted)),
          const SizedBox(height: 18),
          LayoutBuilder(builder: (context, c) {
            const gap = 12.0;
            final columns = c.maxWidth > 640 ? 4 : c.maxWidth > 460 ? 3 : 2;
            final w = (c.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, cat) in categories.indexed)
                  SizedBox(
                    width: w,
                    child: PopIn(
                      key: ValueKey('cat-${cat.id}'),
                      trigger: visit,
                      delay: YMotion.cardStagger * (i % 8),
                      from: 0.8,
                      child: _CategoryCard(category: cat, color: _colors[i % _colors.length]),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _CategoryCard extends ConsumerWidget {
  const _CategoryCard({required this.category, required this.color});

  final CatalogCategory category;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(categoryWordsProvider(category.id)).value ?? const <CatalogEntry>[];
    final found = ref.watch(foundIdsProvider);
    final have = words.where((w) => found.contains(w.id)).length;
    final label = category.label;
    return ToyButton(
      semanticLabel: '$label, ${words.length} words${have > 0 ? ', $have found' : ''}',
      color: color,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      expand: true,
      onPressed: () => context.go(Routes.category(category.id)),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: YText.heading(20), maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 6),
            Text('${words.length} words', style: YText.text(14, color: YColors.mutedStrong, bold: true)),
            if (have > 0)
              Text('$have found', style: YText.text(14, color: YColors.ink, bold: true)),
          ],
        ),
      ),
    );
  }
}
