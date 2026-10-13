import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/word_providers.dart';
import '../../services/audio_service.dart';
import '../../services/providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/activity_header.dart';
import '../../widgets/speaker_button.dart';
import '../../widgets/sticker_toast.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/word_photo.dart';

/// A word's own page (`/word/:id`, D65), opened from its Backpack card or
/// the Gallery: the child's photo of it if they found one (never drawn art,
/// D37), its Tibetan (verified only) and English, the Monlam speaker, and
/// the word activities.
class WordScreen extends ConsumerStatefulWidget {
  const WordScreen({super.key, required this.wordId, this.fromScan = false});

  final String wordId;

  /// Opened by tapping the result straight after a scan: offers "Back to
  /// camera" (D77).
  final bool fromScan;

  @override
  ConsumerState<WordScreen> createState() => _WordScreenState();
}

class _WordScreenState extends ConsumerState<WordScreen> {
  final _toast = StickerToastController();
  late final AudioService _audio;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioServiceProvider);
  }

  @override
  void dispose() {
    // Leaving the page stops its sound, so it never plays over the next word.
    _audio.stop();
    _toast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(wordViewProvider(widget.wordId));
    final inBackpack = ref.watch(foundWordProvider(widget.wordId)) != null;
    final showTibetan = w != null && w.verified && w.tibetan.isNotEmpty;
    final sentences = showTibetan
        ? ref.watch(sentencesProvider(w.id)).value ?? const []
        : const [];
    final audio = ref.watch(audioServiceProvider);

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                const ActivityHeader(title: 'My word'),
                const SizedBox(height: 18),
                if (w == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Text(
                      "We couldn't find this word.",
                      textAlign: TextAlign.center,
                      style: YText.heading(22),
                    ),
                  )
                else ...[
                  Center(
                    child: Transform.rotate(
                      angle: -0.02,
                      child: WordPhoto(
                        photoId: w.photoId,
                        imageUrl: w.imageUrl,
                        size: 220,
                        radius: 18,
                        semanticLabel: inBackpack
                            ? 'Your photo of the ${w.english}'
                            : 'No photo yet',
                      ),
                    ),
                  ),
                  if (!inBackpack)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        'Find one and scan it to add your photo!',
                        textAlign: TextAlign.center,
                        style: YText.text(15, color: YColors.mutedStrong),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Column(
                          children: [
                            if (showTibetan)
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  w.tibetan,
                                  style: YText.tibetan(
                                    56,
                                    color: YColors.maroon,
                                  ),
                                ),
                              ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(w.english, style: YText.heading(30)),
                            ),
                            if (showTibetan && w.phonetic.isNotEmpty)
                              Text(
                                w.phonetic,
                                style: YText.text(16, color: YColors.muted),
                              ),
                          ],
                        ),
                      ),
                      if (showTibetan) ...[
                        const SizedBox(width: 16),
                        SpeakerButton(
                          what: w.english,
                          ready:
                              (w.audioUrl?.isNotEmpty ?? false) ||
                              audio.knowsWord(w.id),
                          toast: _toast,
                          play: () => audio.playWord(w.id, url: w.audioUrl),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (!showTibetan)
                    Text(
                      "We'll learn this one in Tibetan soon!",
                      textAlign: TextAlign.center,
                      style: YText.text(17, color: YColors.mutedStrong),
                    )
                  else ...[
                    _ActivityButton(
                      label: 'Trace it',
                      hint: 'Draw the word with your finger',
                      color: YColors.sky,
                      onPressed: () => context.push(Routes.wordTrace(w.id)),
                    ),
                    if (sentences.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _ActivityButton(
                        label: 'Learn a sentence',
                        hint: 'Use the word in a sentence',
                        color: YColors.yellow,
                        onPressed: () =>
                            context.push(Routes.wordSentence(w.id)),
                      ),
                    ],
                  ],
                ],
                if (widget.fromScan) ...[
                  const SizedBox(height: 20),
                  ToyButton(
                    semanticLabel: 'Back to camera',
                    label: 'Back to camera',
                    color: YColors.white,
                    expand: true,
                    onPressed: () => context.pop(),
                  ),
                ],
              ],
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: Center(child: StickerToast(controller: _toast)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton({
    required this.label,
    required this.hint,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final String hint;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ToyButton(
      semanticLabel: label,
      color: color,
      expand: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: YText.heading(24)),
          Text(hint, style: YText.text(15, color: YColors.ink)),
        ],
      ),
    );
  }
}
