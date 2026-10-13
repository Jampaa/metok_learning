import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/data/curriculum_providers.dart';
import 'package:yonten/data/local_store.dart';
import 'package:yonten/data/models/user_profile.dart';
import 'package:yonten/data/models/word.dart';
import 'package:yonten/data/repositories/local_user_data.dart';
import 'package:yonten/services/local_import.dart';
import 'package:yonten/services/photo_store.dart';

import 'helpers.dart';

class OkUploader implements PhotoUploader {
  @override
  Future<String> upload(String photoId, Uint8List jpeg) async => 'https://s/$photoId';

  @override
  Future<void> deleteAll() async {}
}

void main() {
  final ordered = lessonsInOrder(loadUnit1());

  test('local-mode play is merged into the account once, then cleared', () async {
    final device = MemoryStore();
    final local = LocalUserData(device);
    // Played offline: ཀ done, chest opened, one word with a photo.
    await local.completeLesson(ordered[0], ordered);
    await local.completeLesson(ordered.firstWhere((l) => l.isChest), ordered);
    await device.write(StoreKeys.photoBytes('p1'), 'AQID');
    await local.recordPhoto(PhotoRecord(
        id: 'p1', takenAt: DateTime(2026, 10, 9), status: 'found', wordId: 'apple'));
    await local.recordScan(FoundWord(
        id: 'apple', english: 'apple', tibetan: '', verified: false,
        photoId: 'p1', foundAt: DateTime(2026, 10, 9)));
    await local.updateName('Dolma');
    await local.updateSettings(const UserSettings(sound: false, dailyGoal: 4));

    // The signed-in account (a second store stands in for Firestore).
    final account = LocalUserData(MemoryStore());
    final photos = PhotoStore(device, uploader: OkUploader());
    final import = LocalImport(store: device, target: account, photos: photos);
    expect(await import.run(ordered), isTrue);

    final p = await account.watchProfile().first;
    expect(p.progress.completed, containsAll(['unit1-ka', 'unit1-chest-1']));
    expect(p.progress.currentLessonId, 'unit1-kha');
    expect(p.displayName, 'Dolma');
    expect(p.settings.dailyGoal, 4);
    expect((await account.watchWords().first).single.photoId, 'p1');
    expect((await account.watchStickers().first).single.id, 'chorten');
    expect((await account.watchPhotos().first).single.id, 'p1');
    expect(photos.pendingCount, 1);

    // Cleared, so it never imports twice.
    expect(import.hasLocalData, isFalse);
    expect(await import.run(ordered), isFalse);
    expect(photos.local('p1'), isNotNull);
  });
}
