/// An example sentence for a word (`sentences/{id}`, D64). Read-only for
/// clients. Written by `functions/seed_sentences.py` from the bundled
/// `assets/data/sentences_seed.json`.
///
/// A child sees a sentence only once a person has set [approved]
/// (AGENTS.md). Tibetan comes from the owner or a fluent speaker, never
/// from a model.
class Sentence {
  const Sentence({
    required this.id,
    required this.wordId,
    required this.english,
    required this.tibetan,
    required this.approved,
    this.word,
    this.audioUrl,
  });

  final String id;
  final String wordId;
  final String english;
  final String tibetan;
  final bool approved;

  /// The word exactly as it's written in this sentence, when that differs
  /// from the dictionary form (e.g. with a particle). Defaults to the
  /// word's own Tibetan.
  final String? word;

  /// Monlam audio for the whole sentence, once generated.
  final String? audioUrl;

  factory Sentence.fromMap(String id, Map<String, dynamic> m) => Sentence(
        id: id,
        wordId: (m['wordId'] as String?) ?? '',
        english: (m['english'] as String?) ?? '',
        tibetan: (m['tibetan'] as String?) ?? '',
        approved: m['approved'] as bool? ?? false,
        word: m['word'] as String?,
        audioUrl: m['audioUrl'] as String?,
      );

  /// Splits [tibetan] around the word, for highlighting and the blank.
  /// Null when the word can't be found exactly once.
  ({String before, String word, String after})? split(String wordTibetan) {
    final w = (word ?? wordTibetan).trim();
    if (w.isEmpty) return null;
    final at = tibetan.indexOf(w);
    if (at < 0 || tibetan.indexOf(w, at + 1) >= 0) return null;
    return (
      before: tibetan.substring(0, at),
      word: w,
      after: tibetan.substring(at + w.length),
    );
  }
}
