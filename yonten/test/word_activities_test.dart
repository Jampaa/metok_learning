import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/curriculum_providers.dart';
import 'package:yonten/data/local_store.dart';
import 'package:yonten/data/models/sentence.dart';
import 'package:yonten/data/models/word.dart';
import 'package:yonten/data/repositories/local_user_data.dart';
import 'package:yonten/data/repositories/sentence_repository.dart';
import 'package:yonten/services/sample_words.dart';
import 'package:yonten/data/rules.dart';
import 'package:yonten/data/word_providers.dart';
import 'package:yonten/features/backpack/backpack_screen.dart';
import 'package:yonten/features/trace/glyph_mask.dart';
import 'package:yonten/features/trace/trace_pad.dart';
import 'package:yonten/features/trace/trace_target.dart';
import 'package:yonten/widgets/motion_scope.dart';
import 'package:yonten/widgets/speaker_button.dart';
import 'package:yonten/widgets/yonten_sprite.dart';

import 'helpers.dart';

/// Word page, "Trace it" and "Learn a sentence" (D63–D67).
void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/Jomolhari-Regular.ttf').readAsBytesSync();
    await (FontLoader('Jomolhari')
          ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes)))))
        .load();
  });

  FoundWord apple({bool verified = true}) => FoundWord(
      id: 'apple', english: 'apple', tibetan: 'ཀུ་ཤུ', verified: verified,
      foundAt: DateTime(2026, 10, 9));

  // A test fixture, not a Tibetan sentence: only the verified word, in
  // Latin filler. Real sentences come from the owner (D64).
  const fixture = Sentence(
      id: 'apple-test', wordId: 'apple', english: 'Filler apple filler.',
      tibetan: 'AA ཀུ་ཤུ BB', approved: true);

  Future<(ProviderContainer, MemoryStore)> openWord(
    WidgetTester tester, {
    FoundWord? word,
    List<Sentence> sentences = const [],
    RecordingAudio? audio,
  }) async {
    final store = MemoryStore();
    await LocalUserData(store).recordScan(word ?? apple());
    final c = await pumpYonten(tester,
        store: store,
        audio: audio ?? RecordingAudio(),
        overrides: [
          sentenceRepositoryProvider.overrideWithValue(_Sentences(sentences)),
        ]);
    await openTab(tester, 'Backpack');
    await tester.tap(find.byType(WordCard).first);
    await tester.pumpAndSettle();
    return (c, store);
  }

  // Read from the repository: providers behind a pushed route are paused.
  Future<int> xpOf(ProviderContainer c) async =>
      (await c.read(userDataProvider).watchProfile().first).xp;

  group('Word page', () {
    testWidgets('shows the photo, verified Tibetan, English, speaker and Trace it',
        (tester) async {
      await openWord(tester);
      expect(find.bySemanticsLabel('Your photo of the apple'), findsOneWidget);
      expect(find.text('ཀུ་ཤུ'), findsOneWidget);
      expect(find.text('apple'), findsOneWidget);
      expect(find.byType(SpeakerButton), findsOneWidget);
      expect(find.text('Trace it'), findsOneWidget);
      // No approved sentence, so no sentence activity.
      expect(find.text('Learn a sentence'), findsNothing);
    });

    testWidgets('an unverified word shows English only, with no activities',
        (tester) async {
      await openWord(tester, word: apple(verified: false));
      expect(find.text('ཀུ་ཤུ'), findsNothing);
      expect(find.byType(SpeakerButton), findsNothing);
      expect(find.text('Trace it'), findsNothing);
      expect(find.text("We'll learn this one in Tibetan soon!"), findsOneWidget);
    });

    testWidgets('Learn a sentence appears once there is an approved sentence',
        (tester) async {
      await openWord(tester, sentences: [fixture]);
      expect(find.text('Learn a sentence'), findsOneWidget);
    });

    testWidgets('close goes back to the Backpack', (tester) async {
      await openWord(tester);
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.text('My Backpack'), findsOneWidget);
    });
  });

  group('Speaker (Monlam only)', () {
    testWidgets('always tappable; asks for the sound, then says it is coming soon',
        (tester) async {
      final audio = RecordingAudio();
      await openWord(tester, audio: audio);
      final button = find.bySemanticsLabel('Hear apple');
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pump();
      expect(audio.played, ['apple']); // it asks the server
      expect(find.text(SpeakerButton.comingSoon), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('leaving a word page stops its sound', (tester) async {
      final audio = RecordingAudio(ready: true);
      await openWord(tester, audio: audio);
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(audio.stops, greaterThan(0));
    });

    testWidgets('plays with no message once Monlam audio exists', (tester) async {
      final audio = RecordingAudio(ready: true);
      await openWord(tester, audio: audio);
      await tester.tap(find.bySemanticsLabel('Hear apple'));
      await tester.pump();
      expect(audio.played, ['apple']);
      expect(find.text(SpeakerButton.comingSoon), findsNothing);
    });
  });

  group('Trace it', () {
    Future<void> openTrace(WidgetTester tester) async {
      await tester.tap(find.text('Trace it'));
      await tester.pumpAndSettle();
      // The scoring mask renders off the fake clock.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
    }

    /// Draws [paths] (pad coordinates) with one finger.
    Future<void> draw(WidgetTester tester, List<List<Offset>> paths) async {
      final origin = tester.getTopLeft(find.byType(TracePad));
      for (final path in paths) {
        if (path.isEmpty) continue;
        final g = await tester.startGesture(origin + path.first);
        for (final p in path.skip(1)) {
          await g.moveTo(origin + p, timeStamp: const Duration(milliseconds: 8));
        }
        await g.up();
      }
      await tester.pump();
    }

    Future<List<List<Offset>>> skeleton(WidgetTester tester, String text) async {
      final size = tester.getSize(find.byType(TracePad));
      final mask = await tester.runAsync(() => GlyphMask.render(TraceTarget(text), size));
      return mask!.skeletonPaths();
    }

    testWidgets('a careful trace gets "Great tracing!" and XP once a day',
        (tester) async {
      final (c, _) = await openWord(tester);
      await openTrace(tester);
      // Nothing loops while the child traces.
      expect(find.byType(YontenSprite), findsNothing);
      expect(find.byType(LoopBuilder), findsNothing);

      final xp = (await tester.runAsync(() => xpOf(c)))!;
      await draw(tester, await skeleton(tester, 'ཀུ་ཤུ'));
      await tester.tap(find.text("I'm done!"));
      await tester.pumpAndSettle();
      expect(find.text('Great tracing!'), findsOneWidget);
      expect(find.bySemanticsLabel('3 of 3 stars'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'\+10 XP')), findsOneWidget);
      expect(await tester.runAsync(() => xpOf(c)), xp + GameRules.xpPerActivity);

      // Tracing again the same day: still great, no more XP.
      await tester.tap(find.text('Trace again'));
      await tester.pumpAndSettle();
      await draw(tester, await skeleton(tester, 'ཀུ་ཤུ'));
      await tester.tap(find.text("I'm done!"));
      await tester.pumpAndSettle();
      expect(find.text('Great tracing!'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'\+10 XP')), findsNothing);
      expect(await tester.runAsync(() => xpOf(c)), xp + GameRules.xpPerActivity);
    });

    testWidgets('a scribble gets a gentle "try once more" and the dotted guide',
        (tester) async {
      final (c, _) = await openWord(tester);
      await openTrace(tester);
      final size = tester.getSize(find.byType(TracePad));
      final xp = (await tester.runAsync(() => xpOf(c)))!;
      await draw(tester, [
        [
          for (var y = 8.0, i = 0; y < size.height - 8; y += 14, i++)
            Offset(i.isEven ? 8 : size.width - 8, y),
        ],
      ]);
      await tester.tap(find.text("I'm done!"));
      await tester.pumpAndSettle();
      expect(find.text("Let's try once more!"), findsOneWidget);
      expect(find.text('Follow the blue dots'), findsOneWidget);
      expect(tester.widget<TracePad>(find.byType(TracePad)).missed, isNotEmpty);
      expect(await tester.runAsync(() => xpOf(c)), xp);

      // Keep tracing hides the message; undo and clear work.
      await tester.tap(find.text('Keep tracing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(tester.widget<TracePad>(find.byType(TracePad)).controller.isEmpty, isTrue);
    });

    testWidgets('a second finger and a palm are ignored', (tester) async {
      await openWord(tester);
      await openTrace(tester);
      final origin = tester.getTopLeft(find.byType(TracePad));
      final pad = tester.widget<TracePad>(find.byType(TracePad));
      final first = await tester.startGesture(origin + const Offset(40, 40), pointer: 1);
      final second = await tester.startGesture(origin + const Offset(200, 200), pointer: 2);
      await first.moveTo(origin + const Offset(80, 40));
      await second.moveTo(origin + const Offset(220, 220));
      await first.up();
      await second.up();
      expect(pad.controller.strokes, hasLength(1));
      // A palm-sized contact draws nothing.
      final palm = TestPointer(3);
      await tester.sendEventToBinding(palm.down(origin + const Offset(100, 100))
          .copyWith(radiusMajor: 60));
      await tester.sendEventToBinding(palm.up());
      await tester.pump();
      expect(pad.controller.strokes, hasLength(1));
    });
  });

  group('Learn a sentence', () {
    testWidgets('shows the word in the sentence, then a blank to fill',
        (tester) async {
      final (c, _) = await openWord(tester, sentences: [fixture]);
      await tester.tap(find.text('Learn a sentence'));
      await tester.pumpAndSettle();
      expect(find.text('Filler apple filler.'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Hear the sentence')), findsOneWidget);

      await tester.tap(find.text('Fill in the word'));
      await tester.pumpAndSettle();
      expect(find.text('Which word fits?'), findsOneWidget);
      expect(find.byKey(const ValueKey('blank')), findsOneWidget);

      // Three choices: apple plus two other verified words.
      expect(find.bySemanticsLabel('apple'), findsOneWidget);
      expect(find.bySemanticsLabel('water'), findsOneWidget);

      final xp = (await tester.runAsync(() => xpOf(c)))!;
      await tester.tap(find.bySemanticsLabel('water'));
      await tester.pump();
      expect(find.text('Try another one!'), findsOneWidget);
      expect(await tester.runAsync(() => xpOf(c)), xp);
      await tester.pump(const Duration(seconds: 4));

      await tester.tap(find.bySemanticsLabel('apple'));
      await tester.pumpAndSettle();
      expect(find.text('You did it!'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'\+10 XP')), findsOneWidget);
      expect(await tester.runAsync(() => xpOf(c)), xp + GameRules.xpPerActivity);

      // One sentence: offer to play again.
      await tester.tap(find.text('Play again'));
      await tester.pumpAndSettle();
      expect(find.text('Fill in the word'), findsOneWidget);
    });

    test('only approved sentences with Tibetan come out of the bundled file',
        () async {
      final repo = LocalSentenceRepository(bundle: _Bundle('''
        {"sentences": [
          {"id": "a1", "wordId": "apple", "english": "x", "tibetan": "AA ཀུ་ཤུ", "approved": true},
          {"id": "a2", "wordId": "apple", "english": "x", "tibetan": "AA ཀུ་ཤུ", "approved": false},
          {"id": "a3", "wordId": "apple", "english": "x", "tibetan": "", "approved": true},
          {"id": "w1", "wordId": "water", "english": "x", "tibetan": "ཆུ", "approved": true}
        ]}'''));
      expect([for (final s in await repo.forWord('apple')) s.id], ['a1']);
    });

    test('the bundled seed file holds no unapproved Tibetan', () async {
      final text = File('assets/data/sentences_seed.json').readAsStringSync();
      final all = (jsonDecode(text) as Map)['sentences'] as List;
      final vocab = {
        for (final v in (jsonDecode(File('assets/data/vocab_seed.json').readAsStringSync())
                as Map)['vocab'] as List)
          (v as Map)['id']: v['tibetan'] as String,
      };
      for (final e in all.cast<Map>()) {
        final s = Sentence.fromMap(e['id'] as String, Map<String, dynamic>.from(e));
        if (s.tibetan.isEmpty) continue;
        expect(s.approved, isTrue, reason: '${s.id} is in the app bundle');
        expect(s.split(vocab[s.wordId] ?? ''), isNotNull,
            reason: '${s.id}: the word must appear exactly once');
      }
      // And the app reads it.
      await LocalSentenceRepository(bundle: _Bundle(text)).forWord('apple');
    });

    test('split finds the word once, or gives up', () {
      expect(fixture.split('ཀུ་ཤུ')!.before, 'AA ');
      expect(fixture.split('ཆུ'), isNull);
      const twice = Sentence(id: 't', wordId: 'apple', english: '', tibetan: 'ཀུ་ཤུ ཀུ་ཤུ', approved: true);
      expect(twice.split('ཀུ་ཤུ'), isNull);
    });
  });

  group('Sample words are taken back out (D76)', () {
    test('apple and water without a photo go; a scanned one stays', () async {
      final store = MemoryStore();
      final repo = LocalUserData(store);
      await repo.addSampleWords([apple(), FoundWord(
          id: 'water', english: 'water', tibetan: 'ཆུ', verified: true,
          foundAt: DateTime(2026, 10, 9))]);
      await store.write(StoreKeys.samplesAdded('local'), true);
      // The child really scanned water later: it has their photo.
      await repo.recordScan(FoundWord(
          id: 'water', english: 'water', tibetan: 'ཆུ', verified: true,
          photoId: 'p1', foundAt: DateTime(2026, 10, 10)));
      final cleanup = SampleWords(repo: repo, store: store, who: 'local');
      await cleanup.removeOnce();
      expect([for (final w in await repo.watchWords().first) w.id], ['water']);

      // Only once: an apple scanned later isn't removed.
      await repo.recordScan(apple().copyWith(photoId: 'p2'));
      await repo.addSampleWords([apple()]);
      await cleanup.removeOnce();
      expect((await repo.watchWords().first).map((w) => w.id).toSet(), {'apple', 'water'});
    });

    test('nothing happens for a child who never got the samples', () async {
      final store = MemoryStore();
      final repo = LocalUserData(store);
      await repo.recordScan(apple());
      await SampleWords(repo: repo, store: store, who: 'local').removeOnce();
      expect((await repo.watchWords().first).map((w) => w.id), ['apple']);
    });
  });

  group('Activity XP (repository)', () {
    test('first time per activity per day: XP, streak and the XP quest', () async {
      var now = DateTime(2026, 10, 9, 10);
      final repo = LocalUserData(MemoryStore(), clock: () => now);
      expect(await repo.recordActivity('trace:apple'), isTrue);
      expect(await repo.recordActivity('trace:apple'), isFalse);
      expect(await repo.recordActivity('trace:water'), isTrue);
      var p = await repo.watchProfile().first;
      expect(p.xp, 2 * GameRules.xpPerActivity);
      expect(p.streak.count, 1);
      final quests = await repo.watchQuests('2026-10-09').first;
      expect(quests!.firstWhere((q) => q.id == GameRules.questXp).progress, 20);

      now = DateTime(2026, 10, 10, 9);
      expect(await repo.recordActivity('trace:apple'), isTrue);
      p = await repo.watchProfile().first;
      expect(p.xp, 3 * GameRules.xpPerActivity);
      expect(p.streak.count, 2);
    });
  });
}

class _Sentences implements SentenceRepository {
  _Sentences(this.all);

  final List<Sentence> all;

  @override
  Future<List<Sentence>> forWord(String wordId) async =>
      [for (final s in all) if (s.wordId == wordId && s.approved) s];
}

class _Bundle extends CachingAssetBundle {
  _Bundle(this.text);

  final String text;

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(text.codeUnits));

  @override
  Future<String> loadString(String key, {bool cache = true}) async => text;
}
