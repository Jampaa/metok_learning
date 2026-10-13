import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/curriculum_providers.dart';
import '../data/local_store.dart';
import '../data/repositories/user_data_repository.dart';
import 'photo_store.dart';
import 'providers.dart';

/// Parent-controlled deletion (Phase 11b; store and COPPA requirements,
/// DECISIONS.md D37, D59). Every method returns a message for the parent
/// and never throws.
class DataDeletion {
  DataDeletion({
    required this.repo,
    required this.photos,
    required this.store,
    this.auth,
  });

  final UserDataRepository repo;
  final PhotoStore photos;
  final KeyValueStore store;

  /// Null in local mode.
  final FirebaseAuth? auth;

  /// Deletes every photo (device, Storage, records). Words stay, with
  /// a blank picture.
  Future<String> deletePhotos() async {
    try {
      await store.remove(StoreKeys.scanQueue);
      await repo.deletePhotoRecords();
      await photos.deleteAll();
      return 'All photos are deleted.';
    } catch (_) {
      return 'Photos on this device are deleted. Connect to the internet and '
          'try again to delete the copies in the cloud.';
    }
  }

  /// Deletes all of the child's data and, when signed in, the account.
  Future<String> deleteEverything() async {
    try {
      await store.remove(StoreKeys.scanQueue);
      await photos.deleteAll();
      await repo.deleteEverything();
      for (final k in store.keys.toList()) {
        await store.remove(k);
      }
    } catch (_) {
      return 'Some data could not be deleted. Connect to the internet and try again.';
    }
    final user = auth?.currentUser;
    if (user == null) return 'Everything is deleted.';
    try {
      await user.delete();
      return 'Everything, including the account, is deleted. Please close '
          'and reopen Yonten to start fresh.';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return 'All data is deleted. To also remove the linked account, sign '
            'in again and repeat this step.';
      }
      return 'All data is deleted, but the account could not be removed (${e.code}).';
    }
  }
}

final dataDeletionProvider = Provider<DataDeletion>((ref) {
  final b = ref.watch(backendProvider);
  return DataDeletion(
    repo: ref.watch(userDataProvider),
    photos: ref.watch(photoStoreProvider),
    store: b.store,
    auth: b.online ? FirebaseAuth.instance : null,
  );
});
