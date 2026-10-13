import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../data/local_store.dart';
import '../data/repositories/vocab_repository.dart';

/// What happened when the child pressed a speaker button.
enum PlayResult {
  played,

  /// No Monlam audio yet (not generated, quota out, offline). The button
  /// says "Sound is coming soon"; there's no other voice (D66).
  notReady,

  /// A grown-up switched sound off in Parent Settings.
  soundOff,
}

/// Plays Monlam audio for words, letters and sentences (spec §8.2, D66).
/// Audio is generated once on the server and stored in Cloud Storage; the
/// app only plays it back. Never a browser voice or any other fallback.
abstract interface class AudioService {
  /// Plays [wordId]. [url] skips the lookup when the caller already has it.
  /// Never throws: no audio is better than an error for a child.
  Future<PlayResult> playWord(String? wordId, {String? url});

  /// Plays an approved sentence's audio (`get_sentence_audio`).
  Future<PlayResult> playSentence(String sentenceId, {String? url});

  /// Whether this device already knows where the audio is (so the first
  /// tap won't need to wait for it to be made).
  bool knowsWord(String wordId);
  bool knowsSentence(String sentenceId);

  /// Stops whatever is playing, and drops any sound still being fetched
  /// (leaving a word page; D77).
  Future<void> stop();
}

/// Fallback while audio isn't available (local mode, tests).
class SilentAudioService implements AudioService {
  const SilentAudioService();

  @override
  Future<PlayResult> playWord(String? wordId, {String? url}) async =>
      PlayResult.notReady;

  @override
  Future<PlayResult> playSentence(String sentenceId, {String? url}) async =>
      PlayResult.notReady;

  @override
  bool knowsWord(String wordId) => false;

  @override
  bool knowsSentence(String sentenceId) => false;

  @override
  Future<void> stop() async {}
}

/// Finds the URL (given, remembered on this device, `vocab/{id}.audioUrl`,
/// or the `get_word_audio` / `get_sentence_audio` callable, which
/// generates it the first time) and plays it with just_audio. As soon as
/// the Monlam key works on the server, the callables start returning URLs
/// and muted buttons start speaking; the app needs no change.
class MonlamAudioService implements AudioService {
  MonlamAudioService({
    required this.vocab,
    required this.cache,
    this.functions,
    required this.soundOn,
  });

  final VocabRepository vocab;
  final AudioPathCache cache;
  final FirebaseFunctions? functions;
  final bool Function() soundOn;
  AudioPlayer? _player;

  /// Bumped by every play and stop. A sound that arrives after a newer tap
  /// isn't played: making audio can take seconds, and a late reply for an
  /// earlier word must not play over the next one (D77).
  int _ticket = 0;

  /// Audio being made right now, per word or sentence, so a second tap
  /// waits for the same request instead of starting another.
  final _inFlight = <String, Future<String?>>{};

  static String _sentenceKey(String id) => 'sentence:$id';

  Future<String?> _call(String name, Map<String, dynamic> args) async {
    final f = functions;
    if (f == null) return null;
    final result = await f.httpsCallable(name).call<Map<String, dynamic>>(args);
    return result.data['audioUrl'] as String?;
  }

  Future<String?> _resolveWord(String wordId) async {
    final remembered = cache.pathFor(wordId);
    if (remembered != null) return remembered;
    final fromCatalog = (await vocab.get(wordId))?.audioUrl;
    if (fromCatalog != null && fromCatalog.isNotEmpty) return fromCatalog;
    return _call('get_word_audio', {'wordId': wordId});
  }

  Future<PlayResult> _play(String? key, Future<String?> Function() resolve,
      {String? url}) async {
    if (!soundOn()) return PlayResult.soundOff;
    final ticket = ++_ticket;
    await _player?.stop();
    try {
      String? resolved = (url != null && url.isNotEmpty) ? url : null;
      if (resolved == null) {
        final job = key == null ? resolve() : _inFlight[key] ??= resolve();
        try {
          resolved = await job;
        } finally {
          if (key != null) _inFlight.remove(key);
        }
      }
      if (resolved == null || resolved.isEmpty) return PlayResult.notReady;
      if (key != null) await cache.remember(key, resolved);
      // A newer tap (or leaving the page) came in while this was being made.
      if (ticket != _ticket) return PlayResult.played;
      final player = _player ??= AudioPlayer();
      await player.setUrl(resolved);
      if (ticket != _ticket) return PlayResult.played;
      await player.seek(Duration.zero);
      await player.play();
      return PlayResult.played;
    } catch (e) {
      // e.g. Monlam quota expired ("Audio isn't ready yet") or offline.
      debugPrint('Yonten: no audio for $key ($e)');
      return PlayResult.notReady;
    }
  }

  @override
  Future<PlayResult> playWord(String? wordId, {String? url}) async {
    if (wordId == null && url == null) return PlayResult.notReady;
    return _play(wordId, () => _resolveWord(wordId!), url: url);
  }

  @override
  Future<PlayResult> playSentence(String sentenceId, {String? url}) {
    final key = _sentenceKey(sentenceId);
    return _play(
      key,
      () async =>
          cache.pathFor(key) ??
          await _call('get_sentence_audio', {'sentenceId': sentenceId}),
      url: url,
    );
  }

  @override
  bool knowsWord(String wordId) => cache.pathFor(wordId) != null;

  @override
  bool knowsSentence(String sentenceId) =>
      cache.pathFor(_sentenceKey(sentenceId)) != null;

  @override
  Future<void> stop() async {
    _ticket++;
    await _player?.stop();
  }
}
