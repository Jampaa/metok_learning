/// Route paths in one place.
abstract final class Routes {
  /// Words by category; the app opens here (D73).
  static const gallery = '/gallery';
  static String category(String id) => '$gallery/${Uri.encodeComponent(id)}';
  static const backpack = '/backpack';
  static const quests = '/quests';
  static const me = '/me';
  static const scan = '/scan';

  /// Parent area, opened by the hold-to-unlock button on Me.
  static const parents = '/parents';

  /// A Backpack word's page, and its activities (D65).
  static const word = '/word/:id';
  static String wordPage(String id) => '/word/${Uri.encodeComponent(id)}';

  /// The word page opened from a fresh scan result: it offers "Back to
  /// camera".
  static String wordFromScan(String id) => '${wordPage(id)}?from=scan';
  static String wordTrace(String id) => '${wordPage(id)}/trace';
  static String wordSentence(String id) => '${wordPage(id)}/sentence';

  /// Legal pages and the beta notice (D79). /terms and /privacy are also
  /// public web addresses, shown before sign-in.
  static const terms = '/terms';
  static const privacy = '/privacy';
  static const beta = '/beta';

  /// Hidden developer screen (tokens, images, data debug); URL only, and
  /// left out of release builds.
  static const dev = '/dev';
}
