import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/local_store.dart';
import 'package:yonten/features/legal/beta_notice.dart';
import 'package:yonten/features/legal/legal_screen.dart';

Widget _host(Widget child) => MediaQuery(
      data: const MediaQueryData(size: Size(400, 800), disableAnimations: true),
      child: MaterialApp(home: child),
    );

void main() {
  test('parseLegal reads headings, bullets, steps and paragraphs', () {
    final blocks = parseLegal(
        '# Title\n\nIntro line\nsecond line\n\n## Part\n\n- one\n- **two**\n\n1. first\n2. second\n');
    expect(blocks.map((b) => b.kind), [
      LegalBlockKind.paragraph,
      LegalBlockKind.heading,
      LegalBlockKind.bullet,
      LegalBlockKind.bullet,
      LegalBlockKind.numbered,
      LegalBlockKind.numbered,
    ]);
    expect(blocks.first.text, 'Intro line\nsecond line');
    expect(blocks[5].number, 2);
  });

  test('legal files exist, parse and carry the contact email', () {
    for (final doc in LegalDoc.values) {
      final text = File(doc.asset).readAsStringSync();
      expect(parseLegal(text).where((b) => b.kind == LegalBlockKind.heading),
          isNotEmpty);
      expect(text, contains(legalContactEmail));
      expect(text, isNot(contains('[')), reason: 'no unfilled placeholders');
    }
  });

  test('web paths open the right page', () {
    expect(LegalDoc.fromPath('/privacy'), LegalDoc.privacy);
    expect(LegalDoc.fromPath('/terms/'), LegalDoc.terms);
    expect(LegalDoc.fromPath('/gallery'), isNull);
  });

  test('the notice counts as seen only for the current version', () async {
    final store = MemoryStore();
    expect(betaNoticeSeen(store), isFalse);
    await store.write(betaNoticeKey, betaNoticeVersion - 1);
    expect(betaNoticeSeen(store), isFalse);
    await markBetaNoticeSeen(store);
    expect(betaNoticeSeen(store), isTrue);
  });

  testWidgets('beta notice: links open the pages, I understand accepts',
      (tester) async {
    final opened = <LegalDoc>[];
    var accepted = false;
    await tester.pumpWidget(_host(BetaNoticeScreen(
      onOpen: opened.add,
      onAccept: () => accepted = true,
    )));
    expect(find.text('Yonten is in beta'), findsOneWidget);
    expect(find.textContaining('Melong'), findsOneWidget);

    await tester.tap(find.text('Terms of Use'));
    await tester.tap(find.text('Privacy Policy'));
    expect(opened, [LegalDoc.terms, LegalDoc.privacy]);

    await tester.scrollUntilVisible(find.text('I understand'), 200);
    await tester.tap(find.text('I understand'));
    expect(accepted, isTrue);
  });

  testWidgets('legal page shows the bundled text', (tester) async {
    await tester.pumpWidget(_host(const LegalScreen(doc: LegalDoc.terms)));
    await tester.pumpAndSettle();
    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('3. AI can make mistakes'), findsOneWidget);
  });
}
