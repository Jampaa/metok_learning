import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

import '../models/catalog.dart';

/// The common-word catalog, by category, for the Gallery (D73).
abstract interface class CatalogRepository {
  /// Categories in display order.
  Future<List<CatalogCategory>> categories();
  Future<List<CatalogEntry>> words(String category);
  Future<CatalogEntry?> word(String id);
}

/// Bundled `assets/data/catalog.json` (verified Tibetan only).
class LocalCatalogRepository implements CatalogRepository {
  LocalCatalogRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  ({List<CatalogCategory> categories, List<CatalogEntry> words})? _cache;

  static const asset = 'assets/data/catalog.json';

  Future<({List<CatalogCategory> categories, List<CatalogEntry> words})> _load() async {
    if (_cache != null) return _cache!;
    try {
      final root = jsonDecode(await _bundle.loadString(asset, cache: false))
          as Map<String, dynamic>;
      return _cache = (
        categories: [
          for (final c in root['categories'] as List)
            CatalogCategory((c as Map)['id'] as String, c['label'] as String),
        ],
        words: [
          for (final e in root['words'] as List)
            CatalogEntry.fromMap((e as Map)['id'] as String, Map<String, dynamic>.from(e)),
        ],
      );
    } catch (_) {
      return _cache = (categories: const <CatalogCategory>[], words: const <CatalogEntry>[]);
    }
  }

  @override
  Future<List<CatalogCategory>> categories() async => (await _load()).categories;

  @override
  Future<List<CatalogEntry>> words(String category) async =>
      [for (final w in (await _load()).words) if (w.category == category) w];

  @override
  Future<CatalogEntry?> word(String id) async {
    for (final w in (await _load()).words) {
      if (w.id == id) return w;
    }
    return null;
  }
}

/// The bundled catalog, updated from Firestore `vocab` where the server has
/// newer data (a fixed word, a verified translation, an audio URL). Words
/// only in Firestore with a known category are added. Offline, the bundled
/// copy is used as is.
class FirestoreCatalogRepository implements CatalogRepository {
  FirestoreCatalogRepository(this._db, this._local);

  final FirebaseFirestore _db;
  final CatalogRepository _local;

  @override
  Future<List<CatalogCategory>> categories() => _local.categories();

  @override
  Future<List<CatalogEntry>> words(String category) async {
    final local = await _local.words(category);
    final query = _db.collection('vocab').where('category', isEqualTo: category);
    for (final source in [Source.cache, Source.serverAndCache]) {
      try {
        final q = await query
            .get(GetOptions(source: source))
            .timeout(const Duration(seconds: 4));
        if (q.docs.isEmpty) continue;
        final remote = {for (final d in q.docs) d.id: CatalogEntry.fromMap(d.id, d.data())};
        return [
          for (final w in local) remote.remove(w.id) ?? w,
          ...remote.values,
        ]..sort((a, b) => a.english.toLowerCase().compareTo(b.english.toLowerCase()));
      } catch (_) {}
    }
    return local;
  }

  @override
  Future<CatalogEntry?> word(String id) async {
    final ref = _db.collection('vocab').doc(id);
    for (final source in [Source.cache, Source.serverAndCache]) {
      try {
        final d = await ref
            .get(GetOptions(source: source))
            .timeout(const Duration(seconds: 4));
        if (d.exists) return CatalogEntry.fromMap(d.id, d.data()!);
      } catch (_) {}
    }
    return _local.word(id);
  }
}
