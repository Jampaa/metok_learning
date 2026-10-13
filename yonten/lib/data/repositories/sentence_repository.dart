import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

import '../models/sentence.dart';

/// Example sentences, `sentences/{id}` (read-only for clients, D64).
/// Only approved sentences ever come out of here.
abstract interface class SentenceRepository {
  Future<List<Sentence>> forWord(String wordId);
}

/// Bundled `assets/data/sentences_seed.json`: the offline source, and what
/// the seed script uploads.
class LocalSentenceRepository implements SentenceRepository {
  LocalSentenceRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  List<Sentence>? _cache;

  static const asset = 'assets/data/sentences_seed.json';

  Future<List<Sentence>> _all() async {
    if (_cache != null) return _cache!;
    try {
      final root = jsonDecode(await _bundle.loadString(asset, cache: false))
          as Map<String, dynamic>;
      return _cache = [
        for (final e in root['sentences'] as List)
          Sentence.fromMap(
              (e as Map)['id'] as String, Map<String, dynamic>.from(e)),
      ];
    } catch (_) {
      return _cache = const [];
    }
  }

  @override
  Future<List<Sentence>> forWord(String wordId) async => [
        for (final s in await _all())
          if (s.wordId == wordId && s.approved && s.tibetan.isNotEmpty) s,
      ];
}

/// Firestore first (cache, then server), the bundled file when there's
/// nothing there. The query asks for approved sentences only, which is
/// also all the rules allow.
class FirestoreSentenceRepository implements SentenceRepository {
  FirestoreSentenceRepository(this._db, this._fallback);

  final FirebaseFirestore _db;
  final SentenceRepository _fallback;

  @override
  Future<List<Sentence>> forWord(String wordId) async {
    final query = _db
        .collection('sentences')
        .where('wordId', isEqualTo: wordId)
        .where('approved', isEqualTo: true);
    for (final source in [Source.cache, Source.serverAndCache]) {
      try {
        final q = await query
            .get(GetOptions(source: source))
            .timeout(const Duration(seconds: 4));
        final found = [
          for (final d in q.docs)
            if (d.data()['approved'] == true) Sentence.fromMap(d.id, d.data()),
        ]..sort((a, b) => a.id.compareTo(b.id));
        if (found.isNotEmpty) return found;
      } catch (_) {}
    }
    return _fallback.forWord(wordId);
  }
}
