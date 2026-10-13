import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'curriculum_providers.dart';
import 'models/catalog.dart';
import 'models/sentence.dart';
import 'models/word.dart';
import 'repositories/catalog_repository.dart';
import 'repositories/sentence_repository.dart';

final sentenceRepositoryProvider = Provider<SentenceRepository>((ref) {
  final local = LocalSentenceRepository();
  return ref.watch(backendProvider).online
      ? FirestoreSentenceRepository(FirebaseFirestore.instance, local)
      : local;
});

/// A word's approved sentences (D64).
final sentencesProvider = FutureProvider.family<List<Sentence>, String>(
  (ref, wordId) => ref.watch(sentenceRepositoryProvider).forWord(wordId),
);

/// A word in the child's Backpack, or null while loading or if it isn't
/// there.
final foundWordProvider = Provider.family<FoundWord?, String>((ref, id) {
  for (final w in ref.watch(wordsProvider).value ?? const <FoundWord>[]) {
    if (w.id == id) return w;
  }
  return null;
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  final local = LocalCatalogRepository();
  return ref.watch(backendProvider).online
      ? FirestoreCatalogRepository(FirebaseFirestore.instance, local)
      : local;
});

final categoriesProvider = FutureProvider<List<CatalogCategory>>(
  (ref) => ref.watch(catalogRepositoryProvider).categories(),
);

/// A category's words for the Gallery. A word with no Tibetan isn't shown
/// there at all (D76).
final categoryWordsProvider = FutureProvider.family<List<CatalogEntry>, String>(
  (ref, category) async => [
    for (final w in await ref.watch(catalogRepositoryProvider).words(category))
      if (w.showTibetan) w,
  ],
);

final catalogEntryProvider = FutureProvider.family<CatalogEntry?, String>(
  (ref, id) => ref.watch(catalogRepositoryProvider).word(id),
);

/// Looks a word up on the server when the app has no Tibetan for it:
/// catalog, then Monlam's dictionary, then Melong (D74). Null offline.
final remoteWordProvider = FutureProvider.family<CatalogEntry?, String>((ref, id) async {
  final lookup = ref.watch(wordLookupProvider);
  if (lookup == null) return null;
  final local = ref.read(foundWordProvider(id)) ??
      (await ref.read(catalogEntryProvider(id).future))?.toWord();
  final category = (await ref.read(catalogEntryProvider(id).future))?.category;
  return lookup(id, english: local?.english ?? id, category: category);
});

/// What a word page shows: the child's own Backpack word (with their
/// photo) if they found it, otherwise the catalog word (no photo yet).
/// When neither has Tibetan, the server's lookup fills it in.
final wordViewProvider = Provider.family<FoundWord?, String>((ref, id) {
  final base = ref.watch(foundWordProvider(id)) ??
      ref.watch(catalogEntryProvider(id)).value?.toWord();
  if (base == null || (base.verified && base.tibetan.isNotEmpty)) return base;
  final remote = ref.watch(remoteWordProvider(id)).value;
  if (remote == null || !remote.showTibetan) return base;
  return FoundWord(
    id: base.id,
    english: base.english,
    tibetan: remote.tibetan,
    verified: true,
    phonetic: base.phonetic,
    imageUrl: base.imageUrl,
    photoId: base.photoId,
    audioUrl: remote.audioUrl ?? base.audioUrl,
    foundAt: base.foundAt,
  );
});

/// Calls the `lookup_word` function. Null when there's no backend.
typedef WordLookup = Future<CatalogEntry?> Function(String id,
    {required String english, String? category});

final wordLookupProvider = Provider<WordLookup?>((ref) {
  if (!ref.watch(backendProvider).online) return null;
  return (id, {required english, category}) async {
    try {
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('lookup_word')
          .call<Map<String, dynamic>>({'wordId': id, 'english': english, 'category': ?category})
          .timeout(const Duration(seconds: 30));
      final w = Map<String, dynamic>.from(r.data['word'] as Map);
      // The server already decided what may be shown (`verified`).
      return CatalogEntry.fromMap(id, w);
    } catch (_) {
      return null; // offline or Monlam busy: the page keeps English
    }
  };
});

/// Ids of the words in the child's Backpack.
final foundIdsProvider = Provider<Set<String>>((ref) => {
      for (final w in ref.watch(wordsProvider).value ?? const <FoundWord>[]) w.id,
    });

/// A word that may show its Tibetan (AGENTS.md: verified only).
typedef VerifiedWord = ({String id, String english, String tibetan});

/// Verified words for the fill-in-the-blank choices: the child's Backpack
/// first, then the starter catalog. Letters come last.
final verifiedWordsProvider = FutureProvider<List<VerifiedWord>>((ref) async {
  final backpack = ref.watch(wordsProvider).value ?? const <FoundWord>[];
  final starter = await ref.watch(vocabRepositoryProvider).starter();
  final seen = <String>{};
  final words = <VerifiedWord>[];
  void add(String id, String english, String tibetan, bool verified) {
    if (!verified || tibetan.isEmpty || !seen.add(tibetan)) return;
    words.add((id: id, english: english, tibetan: tibetan));
  }

  for (final w in backpack) {
    add(w.id, w.english, w.tibetan, w.verified);
  }
  for (final v in starter.where((v) => !v.id.startsWith('letter-'))) {
    add(v.id, v.english, v.tibetan, v.verified);
  }
  for (final v in starter.where((v) => v.id.startsWith('letter-'))) {
    // Alphabet letters are verified by definition (D36).
    add(v.id, v.english, v.tibetan, true);
  }
  return words;
});
