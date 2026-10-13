import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/models/catalog.dart';
import '../../data/word_providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../services/audio_service.dart';
import '../../services/providers.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/speaker_button.dart';
import '../../widgets/sticker_toast.dart';
import '../../widgets/toy_button.dart';

/// One Gallery category: its words, with the ones already in the child's
/// Backpack ticked. Tapping a word opens its word page.
class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({super.key, required this.category});

  final String category;

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen> {
  final _toast = StickerToastController();
  late final AudioService _audio;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioServiceProvider);
  }

  String get category => widget.category;

  @override
  void dispose() {
    _audio.stop();
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words =
        ref.watch(categoryWordsProvider(category)).value ??
        const <CatalogEntry>[];
    final found = ref.watch(foundIdsProvider);
    final label =
        [
          for (final c
              in ref.watch(categoriesProvider).value ??
                  const <CatalogCategory>[])
            if (c.id == category) c.label,
        ].firstOrNull ??
        category;

    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Row(
                children: [
                  SizedBox.square(
                    dimension: 52,
                    child: ToyButton(
                      semanticLabel: 'Back to the Gallery',
                      color: YColors.white,
                      circle: true,
                      padding: EdgeInsets.zero,
                      onPressed: () => context.canPop()
                          ? context.pop()
                          : context.go(Routes.gallery),
                      child: const InkIcon(InkGlyph.close, size: 28),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: YText.heading(28))),
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 64),
                child: Text(
                  '${words.length} words',
                  style: YText.text(15, color: YColors.muted),
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, c) {
                  const gap = 10.0;
                  final columns = c.maxWidth > 640
                      ? 4
                      : c.maxWidth > 460
                      ? 3
                      : 2;
                  final w = (c.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final word in words)
                        SizedBox(
                          width: w,
                          child: Row(
                            children: [
                              Expanded(
                                child: _WordTile(
                                  word: word,
                                  found: found.contains(word.id),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SpeakerButton(
                                size: 44,
                                caption: false,
                                what: word.english,
                                ready:
                                    (word.audioUrl?.isNotEmpty ?? false) ||
                                    _audio.knowsWord(word.id),
                                toast: _toast,
                                play: () => _audio.playWord(
                                  word.id,
                                  url: word.audioUrl,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Center(child: StickerToast(controller: _toast)),
          ),
        ],
      ),
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({required this.word, required this.found});

  final CatalogEntry word;
  final bool found;

  @override
  Widget build(BuildContext context) {
    return ToyButton(
      semanticLabel: '${word.english}${found ? ', in your Backpack' : ''}',
      color: found ? YColors.yellowDone : YColors.white,
      expand: true,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      onPressed: () => context.push(Routes.wordPage(word.id)),
      child: SizedBox(
        width: double.infinity,
        height: 64,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (word.showTibetan)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        word.tibetan,
                        style: YText.tibetan(24, color: YColors.maroon),
                      ),
                    ),
                  Text(
                    word.english,
                    style: YText.label(word.showTibetan ? 15 : 18),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (found) const InkIcon(InkGlyph.check, size: 22),
          ],
        ),
      ),
    );
  }
}
