import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/curriculum_providers.dart';
import '../data/local_store.dart';
import '../data/repositories/user_data_repository.dart';

/// The sample words (apple, water) that D68 put in every Backpack. The
/// owner asked for an empty Backpack instead (D76), so they're no longer
/// added, and a Backpack that got them has them taken out once. A word
/// the child really scanned (it has their photo) stays.
class SampleWords {
  SampleWords({required this.repo, required this.store, required this.who});

  static const ids = ['apple', 'water'];

  final UserDataRepository repo;
  final KeyValueStore store;

  /// The uid, or "local".
  final String who;

  Future<void> removeOnce() async {
    final key = 'samples.removed.$who';
    if (store.read(key) == true) return;
    if (store.read(StoreKeys.samplesAdded(who)) == true) {
      await repo.removeSampleWords(ids);
    }
    await store.write(key, true);
  }
}

/// Null turns the clean-up off (tests).
final sampleWordsProvider = Provider<SampleWords?>((ref) {
  final b = ref.watch(backendProvider);
  return SampleWords(
    repo: ref.watch(userDataProvider),
    store: b.store,
    who: b.online ? b.uid! : 'local',
  );
});
