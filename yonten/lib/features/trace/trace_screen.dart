import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/curriculum_providers.dart';
import '../../data/rules.dart';
import '../../data/word_providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/activity_header.dart';
import '../../widgets/confetti.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/pop_in.dart';
import '../../widgets/sticker_toast.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_surface.dart';
import '../../widgets/yonten_sprite.dart';
import 'glyph_mask.dart';
import 'trace_pad.dart';
import 'trace_score.dart';
import 'trace_target.dart';

/// "Trace it" for a Backpack word (`/word/:id/trace`). Only a verified
/// word can be traced, since tracing shows its Tibetan.
class WordTraceScreen extends ConsumerWidget {
  const WordTraceScreen({super.key, required this.wordId});

  final String wordId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(wordViewProvider(wordId));
    if (w == null || !w.verified || w.tibetan.isEmpty) {
      return const _NothingToTrace();
    }
    return TraceScreen(
      text: w.tibetan,
      english: w.english,
      activityId: GameRules.traceActivity(w.id),
    );
  }
}

/// Tracing (D63): a word or a single letter (ཀ ཁ ག ང…) as a ghost to
/// trace with a finger or stylus, scored on shape (not stroke order), with
/// positive feedback only. Map letter lessons can open this directly with
/// a letter as [text] (follow-up).
class TraceScreen extends ConsumerStatefulWidget {
  const TraceScreen({
    super.key,
    required this.text,
    required this.english,
    this.activityId,
    this.letter = false,
  });

  /// Verified Tibetan only (AGENTS.md).
  final String text;
  final String english;

  /// XP goes to the first 2–3 star trace of this per day. Null: no XP.
  final String? activityId;
  final bool letter;

  @override
  ConsumerState<TraceScreen> createState() => _TraceScreenState();
}

class _TraceScreenState extends ConsumerState<TraceScreen> {
  late final TraceTarget _target = TraceTarget(widget.text);
  final _ink = TraceController();
  final _toast = StickerToastController();
  final _yonten = YontenController();
  Size? _size;
  Future<GlyphMask>? _mask;
  double _inkWidth = 16;
  TraceScore? _result;
  List<Offset> _missed = const [];
  bool _xp = false;
  int _confetti = 0;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _ink.addListener(_onInk);
  }

  @override
  void dispose() {
    _ink.removeListener(_onInk);
    _ink.dispose();
    _toast.dispose();
    _yonten.dispose();
    super.dispose();
  }

  void _onInk() => setState(() {});

  void _onSize(Size size) {
    if (size == _size || size.isEmpty) return;
    _size = size;
    final mask = GlyphMask.render(_target, size);
    _mask = mask;
    unawaited(mask.then((m) {
      if (mounted && _mask == mask) {
        setState(() => _inkWidth = TraceScorer.inkWidthFor(m));
      }
    }));
  }

  Future<void> _check() async {
    final pending = _mask;
    if (pending == null || _ink.isEmpty || _checking) return;
    _checking = true;
    final mask = await pending;
    _checking = false;
    if (!mounted || pending != _mask) return;
    final score = TraceScorer.score(mask, _ink.centerlines, inkWidth: _inkWidth);
    setState(() {
      _result = score;
      _missed = score.stars < 3 ? score.missed : const [];
      _xp = false;
    });
    if (!score.passed) return;
    _confetti++;
    _yonten.celebrate();
    final id = widget.activityId;
    if (id != null) {
      final added = await ref.read(userDataProvider).recordActivity(id);
      if (mounted && added) setState(() => _xp = true);
    }
  }

  /// Drawing again hides the result, so nothing moves while tracing.
  void _onStrokeStart() {
    if (_result != null) setState(() => _result = null);
  }

  void _startOver() {
    _ink.clear();
    setState(() {
      _result = null;
      _missed = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final what = widget.letter ? 'letter' : 'word';
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ActivityHeader(title: 'Trace it', tibetan: widget.text),
                  const SizedBox(height: 6),
                  Text(
                    'Trace the $what ${widget.english} with your finger',
                    textAlign: TextAlign.center,
                    style: YText.text(16, color: YColors.mutedStrong),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Semantics(
                      container: true,
                      label: 'Tracing area. Trace the ${widget.english} '
                          '$what with your finger',
                      child: ToySurface(
                        padding: const EdgeInsets.all(4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: TracePad(
                            target: _target,
                            controller: _ink,
                            inkWidth: _inkWidth,
                            missed: _missed,
                            onStrokeStart: _onStrokeStart,
                            onSize: _onSize,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (result == null) _controls() else _feedback(result),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 150,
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

  Widget _controls() {
    final empty = _ink.isEmpty;
    return Row(
      children: [
        Expanded(
          child: ToyButton(
            semanticLabel: 'Undo the last line',
            label: 'Undo',
            color: YColors.white,
            onPressed: empty ? null : _ink.undo,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ToyButton(
            semanticLabel: 'Clear and start over',
            label: 'Clear',
            color: YColors.white,
            onPressed: empty ? null : _startOver,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: ToyButton(
            semanticLabel: "I'm done tracing",
            label: "I'm done!",
            color: YColors.yellow,
            expand: true,
            onPressed: empty ? null : _check,
          ),
        ),
      ],
    );
  }

  Widget _feedback(TraceScore r) {
    final great = r.passed;
    return PopIn(
      from: 0.85,
      child: ToySurface(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                YontenSprite(
                  size: 84,
                  pose: great ? YontenPose.cheerLand : YontenPose.idle,
                  controller: _yonten,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Stars(r.stars),
                      const SizedBox(height: 4),
                      Text(
                        great ? 'Great tracing!' : "Let's try once more!",
                        style: YText.heading(22),
                      ),
                      if (!great && _missed.isNotEmpty)
                        Text('Follow the blue dots',
                            style: YText.text(15, color: YColors.mutedStrong)),
                    ],
                  ),
                ),
                if (_xp) const XpSeal(size: 56),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ToyButton(
                    semanticLabel: great ? 'Trace it again' : 'Start over',
                    label: great ? 'Trace again' : 'Start over',
                    color: YColors.white,
                    onPressed: _startOver,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: great
                      ? ToyButton(
                          semanticLabel: 'All done',
                          label: 'All done',
                          color: YColors.yellow,
                          onPressed: () => ActivityHeader.close(context),
                        )
                      : ToyButton(
                          semanticLabel: 'Keep tracing',
                          label: 'Keep tracing',
                          color: YColors.sky,
                          onPressed: () => setState(() => _result = null),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars(this.stars);

  final int stars;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$stars of 3 stars',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Opacity(
                opacity: i < stars ? 1 : 0.25,
                child: const InkIcon(InkGlyph.star, size: 30),
              ),
            ),
        ],
      ),
    );
  }
}

class _NothingToTrace extends StatelessWidget {
  const _NothingToTrace();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const ActivityHeader(title: 'Trace it'),
              const Spacer(),
              Text("We'll trace this one soon!",
                  textAlign: TextAlign.center, style: YText.heading(24)),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
