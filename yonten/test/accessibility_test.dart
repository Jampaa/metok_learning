import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/local_store.dart';
import 'package:yonten/data/models/sentence.dart';
import 'package:yonten/data/models/word.dart';
import 'package:yonten/data/repositories/local_user_data.dart';
import 'package:yonten/data/repositories/sentence_repository.dart';
import 'package:yonten/data/word_providers.dart';
import 'package:yonten/features/backpack/backpack_screen.dart';

import 'helpers.dart';
import 'phase78_test.dart' show openParentArea;

/// Spec §4: every tappable element has a label and a target of at least
/// 44 px, and text contrast is at least 4.5:1. Checked on every screen.
void main() {
  Future<void> check(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  for (final tab in ['Gallery', 'Backpack', 'Quests', 'Me']) {
    testWidgets('$tab meets the accessibility guidelines', (tester) async {
      final h = tester.ensureSemantics();
      await pumpYonten(tester, demo: true);
      if (tab != 'Gallery') await openTab(tester, tab);
      await check(tester);
      await tester.pump(const Duration(seconds: 3));
      h.dispose();
    });
  }

  testWidgets('Scanner meets the accessibility guidelines', (tester) async {
    final h = tester.ensureSemantics();
    await pumpYonten(tester, scans: [verifiedApple]);
    await tester.tap(find.bySemanticsLabel('Scan').first);
    await tester.pumpAndSettle();
    await check(tester);
    await tester.tap(find.bySemanticsLabel('Take a photo'));
    await tester.pump();
    await tester.pumpAndSettle();
    await check(tester);
    h.dispose();
  });

  testWidgets('The name screen meets the guidelines', (tester) async {
    final h = tester.ensureSemantics();
    await pumpYonten(tester, childName: null);
    await check(tester);
    h.dispose();
  });

  testWidgets('A Gallery category meets the guidelines', (tester) async {
    final h = tester.ensureSemantics();
    await pumpYonten(tester);
    await loadAssets(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Kitchen, ')));
    await loadAssets(tester);
    await check(tester);
    h.dispose();
  });

  testWidgets('Word page, Trace it and Learn a sentence meet the guidelines',
      (tester) async {
    final h = tester.ensureSemantics();
    final store = MemoryStore();
    await LocalUserData(store).recordScan(FoundWord(
        id: 'apple', english: 'apple', tibetan: 'ཀུ་ཤུ', verified: true,
        foundAt: DateTime(2026, 10, 9)));
    await pumpYonten(tester, store: store, overrides: [
      sentenceRepositoryProvider.overrideWithValue(_OneSentence()),
    ]);
    await openTab(tester, 'Backpack');
    await tester.tap(find.byType(WordCard));
    await tester.pumpAndSettle();
    await check(tester);

    await tester.tap(find.text('Trace it'));
    await tester.pumpAndSettle();
    await check(tester);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Learn a sentence'));
    await tester.pumpAndSettle();
    await check(tester);
    await tester.tap(find.text('Fill in the word'));
    await tester.pumpAndSettle();
    await check(tester);
    h.dispose();
  });

  for (final passGate in [false, true]) {
    testWidgets(passGate ? 'Parent area meets the guidelines' : 'Parent gate meets the guidelines',
        (tester) async {
      final h = tester.ensureSemantics();
      await pumpYonten(tester);
      await openParentArea(tester, answer: passGate);
      await check(tester);
      h.dispose();
    });
  }
}

/// A test fixture (only the verified word, in Latin filler), not Tibetan.
class _OneSentence implements SentenceRepository {
  @override
  Future<List<Sentence>> forWord(String wordId) async => const [
        Sentence(id: 'apple-test', wordId: 'apple', english: 'Filler apple filler.',
            tibetan: 'AA ཀུ་ཤུ BB', approved: true),
      ];
}
