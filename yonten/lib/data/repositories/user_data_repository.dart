import '../models/curriculum.dart';
import '../models/progress.dart';
import '../models/user_profile.dart';
import '../models/word.dart';
import '../rules.dart';

/// Everything owned by one child: `users/{uid}` and its subcollections
/// (spec §7). [FirestoreUserData] is the real one; [LocalUserData] is the
/// fallback when Firebase isn't available, with identical behavior.
abstract interface class UserDataRepository {
  /// Emits the profile now and on every change.
  Stream<UserProfile> watchProfile();

  /// Newest first.
  Stream<List<FoundWord>> watchWords();
  Stream<List<EarnedSticker>> watchStickers();
  Stream<List<QuestEntry>?> watchQuests(String date);

  /// Finishes a lesson (forward only). For a chest, also grants its
  /// sticker. Updates stats and the streak.
  Future<void> completeLesson(Lesson lesson, List<Lesson> ordered);

  /// Saves a found word, adds XP, and updates stats, the streak and
  /// today's quests.
  Future<void> recordScan(FoundWord word);

  /// Records a finished word activity (a 2–3 star trace, a right sentence
  /// answer; ids from [GameRules.traceActivity] and
  /// [GameRules.sentenceActivity]). The first time on a given day it adds
  /// XP and counts toward the streak and the XP quest; after that it does
  /// nothing. Returns whether XP was added.
  Future<bool> recordActivity(String activityId);

  /// Puts the sample words in the Backpack (D68): each one only if the
  /// child doesn't have it yet, with no XP, stats or quest progress.
  /// Returns false if it couldn't be done now (e.g. offline), to retry.
  Future<bool> addSampleWords(List<FoundWord> words);

  /// Takes the sample words back out (D76): each of [ids] is removed only
  /// if it has no photo, so a word the child really scanned stays.
  Future<void> removeSampleWords(List<String> ids);

  /// Claims a finished quest for its XP. Does nothing if it isn't finished
  /// or was already claimed.
  Future<void> claimQuest(String date, String questId);

  /// Keeps a record of every photo the child takes (D37).
  Future<void> recordPhoto(PhotoRecord photo);

  /// Forgets a photo that isn't kept (D83).
  Future<void> removePhotoRecord(String photoId);

  /// Newest first.
  Stream<List<PhotoRecord>> watchPhotos();

  /// Called once a photo has uploaded: stores its URL on the photo record
  /// and, if [wordId]'s card uses this photo, on the word too.
  Future<void> attachPhotoUrl(String photoId, String url, {String? wordId});

  Future<void> saveQuests(String date, List<QuestEntry> quests);
  Future<void> addXp(int amount);
  Future<void> updateSettings(UserSettings settings);

  /// The child's name on the Me tab (set in the parent area).
  Future<void> updateName(String name);

  /// Parent request: delete every photo record and remove photos from the
  /// word cards (the words themselves stay).
  Future<void> deletePhotoRecords();

  /// Parent request: delete all of this child's data (profile, words,
  /// stickers, quests, activities, photo records).
  Future<void> deleteEverything();

  /// Debug only: same as [deleteEverything].
  Future<void> debugReset();

  /// Debug only: the spec's demo state (ཀ ཁ ག done, ང active, four words).
  Future<void> debugLoadDemo(List<Lesson> ordered, List<FoundWord> words);

  /// "firestore" or "local", for the gallery.
  String get mode;
}

/// The demo's 3-day streak: the two days before today, and today.
List<String> demoActiveDates(DateTime now) => [
      for (var i = 2; i >= 0; i--) dateKey(DateTime(now.year, now.month, now.day - i)),
    ];

/// The spec's demo progress (§5 Trail).
const demoProgress = MapProgress(
  currentLessonId: 'unit1-nga',
  completed: {'unit1-ka', 'unit1-kha', 'unit1-ga'},
);
