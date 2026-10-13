import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/local_store.dart';
import 'package:yonten/data/models/word.dart';
import 'package:yonten/data/repositories/local_user_data.dart';

import 'helpers.dart';

/// Gallery (D73): categories, a category's words, and word pages for
/// words the child hasn't found yet.
void main() {
  final catalog = jsonDecode(File('assets/data/catalog.json').readAsStringSync()) as Map;

  test('the bundled catalog: 2,000 words, Tibetan only where it may show', () {
    final words = (catalog['words'] as List).cast<Map>();
    expect(words, hasLength(2000));
    for (final w in words) {
      if (w['verified'] != true) expect(w['tibetan'], isEmpty, reason: '${w['id']}');
    }
    expect((catalog['categories'] as List), hasLength(34));
  });

  testWidgets('categories open their words; found words are ticked', (tester) async {
    final store = MemoryStore();
    await LocalUserData(store).recordScan(FoundWord(
        id: 'cup', english: 'cup', tibetan: 'དཀར་ཡོལ', verified: true,
        foundAt: DateTime(2026, 10, 10)));
    await pumpYonten(tester, store: store);
    await loadAssets(tester);
    expect(find.bySemanticsLabel(RegExp(r'^Kitchen, \d+ words, 1 found$')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Kitchen, ')));
    await loadAssets(tester);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.bySemanticsLabel('cup, in your Backpack'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^\w')), findsWidgets);
  });

  testWidgets('a word not yet found opens a page with no photo, ready to trace',
      (tester) async {
    final verified = (catalog['words'] as List).cast<Map>().firstWhere(
        (w) => w['verified'] == true && w['category'] == 'kitchen' && w['id'] != 'cup');
    await pumpYonten(tester);
    await loadAssets(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Kitchen, ')));
    await loadAssets(tester);
    final mug = find.bySemanticsLabel(verified['english'] as String);
    await tester.scrollUntilVisible(mug, 300);
    Scrollable.ensureVisible(tester.element(mug), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(mug);
    await loadAssets(tester);
    expect(find.text('My word'), findsOneWidget);
    expect(find.text('Find one and scan it to add your photo!'), findsOneWidget);
    expect(find.bySemanticsLabel('No photo yet'), findsOneWidget);
    expect(find.text('Trace it'), findsOneWidget);
  });

  testWidgets('a Melong word shows its Tibetan too (D74)', (tester) async {
    final melong = (catalog['words'] as List).cast<Map>().firstWhere(
        (w) => w['needsReview'] == true && w['category'] == 'kitchen');
    await pumpYonten(tester);
    await loadAssets(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Kitchen, ')));
    await loadAssets(tester);
    final tile = find.bySemanticsLabel(melong['english'] as String);
    await tester.scrollUntilVisible(tile, 300);
    Scrollable.ensureVisible(tester.element(tile), alignment: 0.4);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await loadAssets(tester);
    expect(find.text(melong['tibetan'] as String), findsWidgets);
    expect(find.text("We'll learn this one in Tibetan soon!"), findsNothing);
    expect(find.text('Trace it'), findsOneWidget);
  });
}
