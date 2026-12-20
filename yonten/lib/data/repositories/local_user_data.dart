import 'dart:async';

import '../local_store.dart';
import '../models/curriculum.dart';
import '../models/progress.dart';
import '../models/user_profile.dart';
import '../models/word.dart';
import '../rules.dart';
import 'user_data_repository.dart';

/// Local-mode user data, persisted in the key-value store (Hive). Used when
/// Firebase can't start, and in tests.
class LocalUserData implements UserDataRepository {
  LocalUserData(this._store, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;

  final KeyValueStore _store;
  final DateTime Function() _now;
  final _changes = StreamController<void>.broadcast();

  @override
  String get mode => 'local';

  UserProfile get _profile {
    final m = _store.read(StoreKeys.localProfile);
    return m is Map ? UserProfile.fromMap(m.cast()) : const UserProfile();
  }

  List<FoundWord> get _words => [
        for (final e in _list(StoreKeys.localWords))
          FoundWord.fromMap(e['id'] as String, e),
      ]..sort((a, b) => b.foundAt.compareTo(a.foundAt));

  List<EarnedSticker> get _stickers => [
        for (final e in _list(StoreKeys.localStickers))
          EarnedSticker.fromMap(e['id'] as String, e),
      ];

  List<Map<String, dynamic>> _list(String key) {
    final v = _store.read(key);
    if (v is! List) return [];
    return [for (final e in v) Map<String, dynamic>.from(e as Map)];
  }

  Future<void> _saveProfile(UserProfile p) async {
    await _store.write(StoreKeys.localProfile, p.toMap());
    _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<UserProfile> watchProfile() => _watch(() => _profile);

  @override
  Stream<List<FoundWord>> watchWords() => _watch(() => _words);

  @override
  Stream<List<EarnedSticker>> watchStickers() => _watch(() => _stickers);

  @override
  Stream<List<QuestEntry>?> watchQuests(String date) => _watch(() {
        final v = _store.read(StoreKeys.localQuests(date));
        if (v is! List) return null;
        return [
          for (final e in v) QuestEntry.fromMap(Map<String, dynamic>.from(e as Map)),
        ];
      });

  @override
  Future<void> completeLesson(Lesson lesson, List<Lesson> ordered) async {
    final before = _profile;
    final after = GameRules.completeLesson(before, lesson, ordered, _now());
    if (identical(after, before)) return;
    final sticker = lesson.rewardStickerId;
    if (lesson.isChest && sticker != null && !_stickers.any((s) => s.id == sticker)) {
      await _store.write(StoreKeys.localStickers, [
        ..._list(StoreKeys.localStickers),
        {
          'id': sticker,
          ...EarnedSticker(
            id: sticker,
            fromLessonId: lesson.id,
            earnedAt: _now(),
          ).toMap(),
        },
      ]);
    }
    await _saveProfile(after);
  }

  List<QuestEntry>? _quests(String date) {
    final v = _store.read(StoreKeys.localQuests(date));
    if (v is! List) return null;
    return [for (final e in v) QuestEntry.fromMap(Map<String, dynamic>.from(e as Map))];
  }

  @override
  Future<void> recordScan(FoundWord word) async {
    final words = _list(StoreKeys.localWords);
    final isNew = !words.any((e) => e['id'] == word.id);
    final today = dateKey(_now());
    final quests = _quests(today) ??
        GameRules.defaultQuests(dailyGoal: _profile.settings.dailyGoal);
    await _store.write(StoreKeys.localQuests(today), [
      for (final q in GameRules.questsAfterScan(quests, isNewWord: isNew)) q.toMap(),
    ]);
    // A word's card shows the newest photo of it, so a re-find replaces
    // the old entry (the older photo stays in `photos`).
    final entry = {'id': word.id, ...word.toMap()};
    await _store.write(StoreKeys.localWords, [
      for (final e in words)
        if (e['id'] != word.id) e,
      entry,
    ]);
    await _saveProfile(
        GameRules.recordScan(_profile, isNewWord: isNew, now: _now()));
  }

  @override
  Future<bool> recordActivity(String activityId) async {
    final today = dateKey(_now());
    final key = StoreKeys.localActivities(today);
    final done = [for (final e in (_store.read(key) as List?) ?? const []) e as String];
    if (done.contains(activityId)) return false;
    await _store.write(key, [...done, activityId]);
    final quests = _quests(today) ??
        GameRules.defaultQuests(dailyGoal: _profile.settings.dailyGoal);
    await _store.write(StoreKeys.localQuests(today), [
      for (final q in GameRules.questsAfterActivity(quests)) q.toMap(),
    ]);
    await _saveProfile(GameRules.recordActivity(_profile, _now()));
    return true;
  }

  @override
  Future<bool> addSampleWords(List<FoundWord> words) async {
    final have = _list(StoreKeys.localWords);
    final missing = [
      for (final w in words)
        if (!have.any((e) => e['id'] == w.id)) {'id': w.id, ...w.toMap()},
    ];
    if (missing.isNotEmpty) {
      await _store.write(StoreKeys.localWords, [...have, ...missing]);
      _changes.add(null);
    }
    return true;
  }

  @override
  Future<void> removeSampleWords(List<String> ids) async {
    final words = _list(StoreKeys.localWords);
    final kept = [
      for (final e in words)
        if (!ids.contains(e['id']) || e['photoId'] != null) e,
    ];
    if (kept.length == words.length) return;
    await _store.write(StoreKeys.localWords, kept);
    _changes.add(null);
  }

  @override
  Future<void> recordPhoto(PhotoRecord photo) async {
    await _store.write(StoreKeys.localPhotos, [
      for (final e in _list(StoreKeys.localPhotos))
        if (e['id'] != photo.id) e,
      {'id': photo.id, ...photo.toMap()},
    ]);
    _changes.add(null);
  }

  @override
  Future<void> removePhotoRecord(String photoId) async {
    await _store.write(StoreKeys.localPhotos, [
      for (final e in _list(StoreKeys.localPhotos))
        if (e['id'] != photoId) e,
    ]);
    _changes.add(null);
  }

  @override
  Stream<List<PhotoRecord>> watchPhotos() => _watch(() => [
        for (final e in _list(StoreKeys.localPhotos))
          PhotoRecord.fromMap(e['id'] as String, e),
      ]..sort((a, b) => b.takenAt.compareTo(a.takenAt)));

  @override
  Future<void> attachPhotoUrl(String photoId, String url, {String? wordId}) async {
    await _store.write(StoreKeys.localPhotos, [
      for (final e in _list(StoreKeys.localPhotos))
        e['id'] == photoId ? {...e, 'url': url} : e,
    ]);
    if (wordId != null) {
      await _store.write(StoreKeys.localWords, [
        for (final e in _list(StoreKeys.localWords))
          e['id'] == wordId && e['photoId'] == photoId ? {...e, 'imageUrl': url} : e,
      ]);
    }
    _changes.add(null);
  }

  @override
  Future<void> claimQuest(String date, String questId) async {
    final before = _quests(date);
    if (before == null) return;
    final after = GameRules.claim(before, questId);
    if (identical(after, before)) return;
    await _store.write(StoreKeys.localQuests(date), [for (final q in after) q.toMap()]);
    await _saveProfile(_profile.copyWith(xp: _profile.xp + GameRules.questReward));
  }

  @override
  Future<void> saveQuests(String date, List<QuestEntry> quests) async {
    await _store.write(
        StoreKeys.localQuests(date), [for (final q in quests) q.toMap()]);
    _changes.add(null);
  }

  @override
  Future<void> addXp(int amount) async =>
      _saveProfile(_profile.copyWith(xp: _profile.xp + amount));

  @override
  Future<void> updateSettings(UserSettings settings) async =>
      _saveProfile(_profile.copyWith(settings: settings));

  @override
  Future<void> updateName(String name) async =>
      _saveProfile(_profile.copyWith(displayName: name.trim()));

  @override
  Future<void> deletePhotoRecords() async {
    await _store.remove(StoreKeys.localPhotos);
    await _store.write(StoreKeys.localWords, [
      for (final e in _list(StoreKeys.localWords))
        {...e}..remove('photoId')..remove('imageUrl'),
    ]);
    _changes.add(null);
  }

  @override
  Future<void> deleteEverything() => debugReset();

  @override
  Future<void> debugReset() async {
    for (final k in _store.keys.where((k) => k.startsWith('local.')).toList()) {
      await _store.remove(k);
    }
    _changes.add(null);
  }

  @override
  Future<void> debugLoadDemo(List<Lesson> ordered, List<FoundWord> words) async {
    await debugReset();
    await _store.write(StoreKeys.localWords, [
      for (final w in words) {'id': w.id, ...w.toMap()},
    ]);
    await _saveProfile(const UserProfile().copyWith(
      progress: demoProgress,
      stats: Stats(words: words.length, lessons: demoProgress.completed.length),
      streak: Streak(count: 3, lastActiveDate: dateKey(_now())),
      activeDates: demoActiveDates(_now()),
      xp: words.length * GameRules.xpPerWord,
    ));
  }
}
