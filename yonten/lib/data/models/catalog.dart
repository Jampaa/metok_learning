import 'word.dart';

/// A word in the common-word catalog (D69, D73): `vocab/{id}` in Firestore,
/// bundled as `assets/data/catalog.json` for offline use. [tibetan] is
/// Monlam's (dictionary or Melong, D74); empty for anything else.
class CatalogEntry {
  const CatalogEntry({
    required this.id,
    required this.english,
    required this.category,
    required this.tibetan,
    required this.verified,
    this.audioUrl,
  });

  final String id;
  final String english;
  final String category;
  final String tibetan;
  final bool verified;
  final String? audioUrl;

  bool get showTibetan => verified && tibetan.isNotEmpty;

  /// Where Tibetan may come from (D74): Monlam, the owner, the alphabet.
  static const sources = {'monlam_dictionary', 'monlam_llm', 'owner', 'alphabet', 'seed'};

  factory CatalogEntry.fromMap(String id, Map<String, dynamic> m) {
    final checked = (m['verified'] ?? m['reviewed']) as bool? ?? false;
    final hasTibetan = ((m['tibetan'] as String?) ?? '').trim().isNotEmpty;
    final verified = hasTibetan && (checked || sources.contains(m['source']));
    return CatalogEntry(
      id: id,
      english: (m['english'] as String?) ?? id,
      category: (m['category'] as String?) ?? 'other',
      // Never keep Tibetan from anywhere but Monlam, even in memory.
      tibetan: verified ? (m['tibetan'] as String?) ?? '' : '',
      verified: verified,
      audioUrl: verified ? m['audioUrl'] as String? : null,
    );
  }

  /// A word page for a catalog word the child hasn't found yet: no photo.
  FoundWord toWord() => FoundWord(
        id: id,
        english: english,
        tibetan: tibetan,
        verified: showTibetan,
        audioUrl: audioUrl,
        foundAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
}

/// A Gallery category: its id (as stored on each word) and display name.
class CatalogCategory {
  const CatalogCategory(this.id, this.label);

  final String id;
  final String label;
}
