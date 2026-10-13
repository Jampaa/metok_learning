import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:yonten/app/app.dart';
import 'package:yonten/data/curriculum_providers.dart';
import 'package:yonten/data/local_store.dart';
import 'package:yonten/data/models/curriculum.dart';
import 'package:yonten/data/repositories/curriculum_repository.dart';
import 'package:yonten/data/repositories/local_user_data.dart';
import 'package:yonten/services/audio_service.dart';
import 'package:yonten/services/capture_service.dart';
import 'package:yonten/services/providers.dart';
import 'package:yonten/services/sample_words.dart';
import 'package:yonten/services/vision_service.dart';
import 'package:yonten/widgets/motion_scope.dart';
import 'package:image/image.dart' as img;

/// The bundled curriculum, read straight from disk.
List<Chapter> loadUnit1() =>
    parseCurriculum(File('assets/data/curriculum.json').readAsStringSync());

/// Pumps the whole app in local mode with reduced motion on (so loops are
/// stopped and pumpAndSettle can settle). With [demo], the store starts in
/// the spec's demo state (ཀ ཁ ག done, ང active).
Future<ProviderContainer> pumpYonten(
  WidgetTester tester, {
  KeyValueStore? store,
  bool demo = false,
  List<ScanOutcome>? scans,
  AudioService audio = const SilentAudioService(),
  List<Override> overrides = const [],
  bool samples = false,
  String? childName = 'Tashi',
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = store ?? MemoryStore();
  if (demo) {
    await LocalUserData(s).debugLoadDemo(lessonsInOrder(loadUnit1()), const []);
  }
  // A named child, so the one-time "What's your name?" screen (D76)
  // doesn't stand in front of every test. Pass null to see it.
  if (childName != null) await LocalUserData(s).updateName(childName);
  final c = ProviderContainer(overrides: [
    backendProvider.overrideWithValue(Backend(store: s)),
    audioServiceProvider.overrideWithValue(audio),
    captureSourceFactoryProvider.overrideWithValue(FakeCapture.new),
    if (scans != null)
      visionServiceProvider.overrideWith(
          (ref) => MockVisionService(ref.watch(vocabRepositoryProvider), script: scans)),
    if (!samples) sampleWordsProvider.overrideWithValue(null),
    ...overrides,
  ]);
  addTearDown(c.dispose);
  c.read(reducedMotionOverrideProvider.notifier).toggle();
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: const YontenApp(status: 'test'),
  ));
  await tester.pumpAndSettle();
  return c;
}

/// A tiny real JPEG, so the shrink step decodes it like a camera photo.
final testJpeg = Uint8List.fromList(img.encodeJpg(img.Image(width: 16, height: 12)));

/// Stands in for the camera in tests.
class FakeCapture extends CaptureSource {
  @override
  Future<void> init() async {}
  @override
  bool get live => false;
  @override
  bool get canSwitch => false;
  @override
  bool get hasFlash => false;
  @override
  bool get flashOn => false;
  @override
  Widget? preview() => null;
  @override
  Future<Uint8List?> capture() async => testJpeg;
  @override
  Future<void> switchCamera() async {}
  @override
  Future<void> setFlash(bool on) async {}
}

const verifiedApple = ScanFound(ScanWord(
    id: 'apple', english: 'apple', tibetan: 'ཀུ་ཤུ', verified: true,
    audioUrl: 'https://example.com/apple.wav'));

/// Remembers which words and sentences were asked to play. With [ready],
/// it behaves as if Monlam audio exists; otherwise every button is muted.
class RecordingAudio implements AudioService {
  RecordingAudio({this.ready = false});

  final bool ready;
  final played = <String?>[];

  @override
  Future<PlayResult> playWord(String? wordId, {String? url}) async {
    played.add(wordId);
    return ready ? PlayResult.played : PlayResult.notReady;
  }

  @override
  Future<PlayResult> playSentence(String sentenceId, {String? url}) async {
    played.add('sentence:$sentenceId');
    return ready ? PlayResult.played : PlayResult.notReady;
  }

  @override
  bool knowsWord(String wordId) => ready;

  @override
  bool knowsSentence(String sentenceId) => ready;

  int stops = 0;

  @override
  Future<void> stop() async => stops++;
}

/// Lets bundled data files (the 190 KB word catalog) finish loading; their
/// reads run off the test's fake clock.
Future<void> loadAssets(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await tester.pumpAndSettle();
}

/// Taps a bottom-nav tab and lets its screen settle.
Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
