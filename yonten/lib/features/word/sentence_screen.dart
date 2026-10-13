import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/curriculum_providers.dart';
import '../../data/models/sentence.dart';
import '../../data/rules.dart';
import '../../data/word_providers.dart';
import '../../services/providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/activity_header.dart';
import '../../widgets/confetti.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/pop_in.dart';
import '../../widgets/speaker_button.dart';
import '../../widgets/sticker_toast.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_card.dart';
import '../../widgets/yonten_sprite.dart';

/// "Learn a sentence" (`/word/:id/sentence`, D64): each approved sentence
/// with the word in maroon, then fill in the blank. A wrong pick just says
/// "Try another one!"; there's no fail state.
class SentenceScreen extends ConsumerStatefulWidget {
  const SentenceScreen({super.key, required this.wordId});

  final String wordId;

  @override
  ConsumerState<SentenceScreen> createState() => _SentenceScreenState();
}

enum _Phase { learn, quiz, solved }

class _SentenceScreenState extends ConsumerState<SentenceScreen> {
  final _toast = StickerToastController();
  final _yonten = YontenController();
  int _index = 0;
  _Phase _phase = _Phase.learn;
  final _tried = <String>{};
  bool _xp = false;
  int _confetti = 0;
  int _round = 0;

  @override
  void dispose() {
    _toast.dispose();
    _yonten.dispose();
    super.dispose();
  }

  void _go(int index) => setState(() {
        _index = index;
        _phase = _Phase.learn;
        _tried.clear();
        _xp = false;
        _round++;
      });

  Future<void> _pick(Sentence s, String choice, String answer) async {
    if (_phase != _Phase.quiz) return;
    if (choice != answer) {
      setState(() => _tried.add(choice));
      _toast.show('Try another one!');
      return;
    }
    setState(() {
      _phase = _Phase.solved;
      _confetti++;
    });
    _yonten.celebrate();
    final added = await ref
        .read(userDataProvider)
        .recordActivity(GameRules.sentenceActivity(s.id));
    if (mounted && added) setState(() => _xp = true);
  }

  /// The right word plus up to two other verified words, in a fixed but
  /// shuffled order for this round.
  List<VerifiedWord> _options(String answer, String wordId, String english) {
    final others = [
      for (final v in ref.watch(verifiedWordsProvider).value ?? const <VerifiedWord>[])
        if (v.tibetan != answer && v.id != wordId) v,
    ];
    final picked = <VerifiedWord>[
      (id: wordId, english: english, tibetan: answer),
      ...others.take(2),
    ];
    return picked..shuffle(math.Random(_round * 31 + _index));
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(wordViewProvider(widget.wordId));
    final sentences = ref.watch(sentencesProvider(widget.wordId)).value ?? const <Sentence>[];
    final ok = w != null && w.verified && w.tibetan.isNotEmpty && sentences.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                ActivityHeader(
                  title: 'Learn a sentence',
                  tibetan: ok ? w.tibetan : null,
                ),
                const SizedBox(height: 18),
                if (!ok)
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Text("We'll have a sentence for this word soon!",
                        textAlign: TextAlign.center, style: YText.heading(22)),
                  )
                else
                  ..._sentence(sentences[_index % sentences.length], w.tibetan,
                      w.english, sentences.length),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 220,
              child: Center(child: ConfettiBurst(trigger: _confetti, width: 220)),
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

  List<Widget> _sentence(Sentence s, String wordTibetan, String english, int count) {
    final parts = s.split(wordTibetan);
    final audio = ref.watch(audioServiceProvider);
    final quiz = parts != null && _phase != _Phase.learn;
    final style = YText.tibetan(32);

    final Widget tibetan;
    if (parts == null) {
      tibetan = Text(s.tibetan, style: style);
    } else {
      final InlineSpan word = _phase == _Phase.quiz
          ? WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: const _Blank(key: ValueKey('blank')),
            )
          : TextSpan(
              text: parts.word,
              style: YText.tibetan(32, color: YColors.maroon),
            );
      tibetan = Text.rich(TextSpan(
        style: style,
        children: [TextSpan(text: parts.before), word, TextSpan(text: parts.after)],
      ));
    }

    return [
      if (count > 1)
        Text('Sentence ${_index % count + 1} of $count',
            textAlign: TextAlign.center,
            style: YText.text(15, color: YColors.mutedStrong, bold: true)),
      const SizedBox(height: 8),
      ToyCard(
        tiltDegrees: -1,
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  tibetan,
                  const SizedBox(height: 6),
                  Text(s.english, style: YText.text(18, color: YColors.mutedStrong)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SpeakerButton(
              what: 'the sentence',
              ready: (s.audioUrl?.isNotEmpty ?? false) || audio.knowsSentence(s.id),
              toast: _toast,
              play: () => audio.playSentence(s.id, url: s.audioUrl),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      if (_phase == _Phase.learn)
        ToyButton(
          semanticLabel: parts == null ? 'Next' : 'Fill in the word',
          label: parts == null ? (count > 1 ? 'Next sentence' : 'All done') : 'Fill in the word',
          color: YColors.sky,
          expand: true,
          onPressed: parts != null
              ? () => setState(() => _phase = _Phase.quiz)
              : count > 1
                  ? () => _go(_index + 1)
                  : () => ActivityHeader.close(context),
        ),
      if (quiz) ..._quiz(s, parts.word, english, count),
    ];
  }

  List<Widget> _quiz(Sentence s, String answer, String english, int count) {
    final solved = _phase == _Phase.solved;
    final options = _options(answer, widget.wordId, english);
    final last = _index % count == count - 1;
    return [
      Row(
        children: [
          YontenSprite(
            size: 84,
            pose: solved ? YontenPose.cheerLand : YontenPose.idle,
            controller: _yonten,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              solved ? 'You did it!' : 'Which word fits?',
              style: YText.heading(22),
            ),
          ),
          if (_xp) const XpSeal(size: 56),
        ],
      ),
      const SizedBox(height: 12),
      if (!solved)
        Row(
          children: [
            for (final (i, o) in options.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: ToyButton(
                  semanticLabel: o.english,
                  color: YColors.white,
                  muted: _tried.contains(o.tibetan),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  onPressed: () => _pick(s, o.tibetan, answer),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(o.tibetan, style: YText.tibetan(30)),
                  ),
                ),
              ),
            ],
          ],
        )
      else
        PopIn(
          from: 0.85,
          child: Row(
            children: [
              Expanded(
                child: ToyButton(
                  semanticLabel: last ? 'Play again' : 'Next sentence',
                  label: last ? 'Play again' : 'Next sentence',
                  color: YColors.sky,
                  onPressed: () => _go(last ? 0 : _index + 1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ToyButton(
                  semanticLabel: 'All done',
                  label: 'All done',
                  color: YColors.yellow,
                  onPressed: () => ActivityHeader.close(context),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// The empty space where the word goes.
class _Blank extends StatelessWidget {
  const _Blank({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: YColors.yellowTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: YColors.ink, width: 2),
      ),
    );
  }
}
