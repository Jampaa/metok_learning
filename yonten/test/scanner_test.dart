import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/curriculum_providers.dart';
import 'package:yonten/services/vision_service.dart';
import 'package:yonten/widgets/word_photo.dart';

import 'helpers.dart';

void main() {
  Future<void> openScanner(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Scan').first);
    await tester.pumpAndSettle();
    expect(find.text('Magic Eye'), findsOneWidget);
    expect(find.text("Find something to snap!"), findsOneWidget);
    expect(find.text('Point, snap, and discover a word!'), findsOneWidget);
  }

  Future<void> shoot(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Take a photo'));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  String speech(WidgetTester tester) => tester
      .widgetList<RichText>(find.byType(RichText))
      .map((r) => r.text.toPlainText())
      .firstWhere(
          (t) => t.contains('snap!') || t.contains('find') || t.contains('try again') ||
              t.contains('look') || t.contains('later'),
          orElse: () => '');

  testWidgets('a verified find shows the photo, Tibetan and audio button',
      (tester) async {
    final c = await pumpYonten(tester, scans: [verifiedApple]);
    await openScanner(tester);
    await shoot(tester);

    expect(speech(tester), 'ཡག་པོ་རེད། Great find!');
    expect(find.text('ཀུ་ཤུ'), findsOneWidget);
    expect(find.text('apple'), findsOneWidget);
    expect(find.bySemanticsLabel('Play audio'), findsOneWidget);
    expect(find.byType(WordPhoto), findsOneWidget);
    expect(find.bySemanticsLabel('+10 XP'), findsOneWidget);

    final sub = c.listen(wordsProvider, (_, _) {});
    await tester.pump();
    expect(c.read(wordsProvider).value!.single.photoId, isNotNull);
    sub.close();
  });

  testWidgets('an unverified find never shows Tibetan', (tester) async {
    await pumpYonten(tester, scans: [
      const ScanFound(ScanWord(id: 'whisk', english: 'whisk', tibetan: '', verified: false)),
    ]);
    await openScanner(tester);
    await shoot(tester);
    expect(find.text('whisk'), findsOneWidget);
    expect(find.text("We'll learn this one in Tibetan soon!"), findsOneWidget);
    expect(find.bySemanticsLabel('Play audio'), findsNothing);
  });

  testWidgets('after a find, the child can learn the word and come back',
      (tester) async {
    await pumpYonten(tester, scans: [verifiedApple]);
    await openScanner(tester);
    await shoot(tester);
    await tester.tap(find.bySemanticsLabel('Learn this word'));
    await tester.pumpAndSettle();
    expect(find.text('My word'), findsOneWidget);
    expect(find.text('Trace it'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back to camera'));
    await tester.pumpAndSettle();
    expect(find.text('Magic Eye'), findsOneWidget);
  });

  testWidgets('a word page opened from the Backpack has no camera button',
      (tester) async {
    await pumpYonten(tester, scans: [verifiedApple]);
    await openScanner(tester);
    await shoot(tester);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();
    await openTab(tester, 'Backpack');
    await tester.tap(find.text('ཀུ་ཤུ'));
    await tester.pumpAndSettle();
    expect(find.text('My word'), findsOneWidget);
    expect(find.bySemanticsLabel('Back to camera'), findsNothing);
  });

  testWidgets('retry is gentle and returns to looking after 2 s',
      (tester) async {
    await pumpYonten(tester, scans: [const ScanRetry()]);
    await openScanner(tester);
    await shoot(tester);
    expect(speech(tester), "Hmm, let's try again!");
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(speech(tester), "Find something to snap!");
  });

  testWidgets('offline scans are queued with a friendly note', (tester) async {
    await pumpYonten(tester, scans: [const ScanQueued()]);
    await openScanner(tester);
    await shoot(tester);
    expect(find.text('Yonten will check this when we’re back online'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(speech(tester), "Find something to snap!");
  });

  testWidgets('at the daily limit Yonten rests, kindly (D82)', (tester) async {
    await pumpYonten(tester, scans: [const ScanResting()]);
    await openScanner(tester);
    await shoot(tester);
    expect(find.text('Yonten needs a rest. Come back tomorrow!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(speech(tester), "Find something to snap!");
  });

  testWidgets('the shutter after a find starts a new scan', (tester) async {
    await pumpYonten(tester, scans: [verifiedApple]);
    await openScanner(tester);
    await shoot(tester);
    await tester.tap(find.bySemanticsLabel('Scan again'));
    await tester.pumpAndSettle();
    expect(speech(tester), "Find something to snap!");
  });
}
