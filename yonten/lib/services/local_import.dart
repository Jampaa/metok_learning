import '../data/local_store.dart';
import '../data/models/curriculum.dart';
import '../data/models/user_profile.dart';
import '../data/repositories/local_user_data.dart';
import '../data/repositories/user_data_repository.dart';
import 'photo_store.dart';

/// Local-mode recovery (DECISIONS.md D33, D53). If the child ever played
/// without Firebase (e.g. a first launch with no internet), their progress
/// lives under `local.*` on the device. Once the app is signed in, it's
/// merged into the account once, then cleared:
///
/// - lessons: replayed in map order through `completeLesson` (forward only;
///   chests grant their stickers),
/// - words: through `recordScan`, with their photos queued for upload,
/// - photo records, name and settings.
///
/// Quest claims and XP from claims made in local mode aren't carried over.
class LocalImport {
  LocalImport({required this.store, required this.target, required this.photos});

  final KeyValueStore store;
  final UserDataRepository target;
  final PhotoStore photos;

  bool get hasLocalData =>
      store.keys.any((k) => k == StoreKeys.localProfile || k == StoreKeys.localWords);

  /// Returns true if something was imported.
  Future<bool> run(List<Lesson> ordered) async {
    if (!hasLocalData || ordered.isEmpty) return false;
    final local = LocalUserData(store);
    final profile = await local.watchProfile().first;
    final words = await local.watchWords().first;
    final photoRecords = await local.watchPhotos().first;

    for (final lesson in ordered) {
      if (profile.progress.isDone(lesson.id)) {
        await target.completeLesson(lesson, ordered);
      }
    }
    for (final w in words.reversed) {
      await target.recordScan(w);
    }
    for (final p in photoRecords) {
      await target.recordPhoto(p);
      await photos.queueUpload(p.id, wordId: p.wordId, checked: p.status != 'queued');
    }
    if (profile.displayName != const UserProfile().displayName) {
      await target.updateName(profile.displayName);
    }
    await target.updateSettings(profile.settings);

    // Photo bytes (`photo.*`) and queues stay: uploads are still pending.
    for (final k in store.keys.where((k) => k.startsWith('local.')).toList()) {
      await store.remove(k);
    }
    return true;
  }
}
