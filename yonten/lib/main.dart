import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app/root.dart';
import 'data/local_store.dart';
import 'firebase_options.dart';
import 'services/providers.dart';

/// `flutter run --dart-define=USE_EMULATORS=true` talks to the local
/// Firebase emulators (`firebase emulators:start`) instead of production.
const _useEmulators = bool.fromEnvironment('USE_EMULATORS');

/// reCAPTCHA Enterprise site key for App Check on the web
/// (`--dart-define=APP_CHECK_SITE_KEY=...`). Public by design: it identifies
/// the site, it isn't a secret. Without it App Check stays off (D52).
const _appCheckSiteKey = String.fromEnvironment('APP_CHECK_SITE_KEY');

Future<void> _activateAppCheck() async {
  if (_useEmulators) return;
  if (kIsWeb && _appCheckSiteKey.isEmpty) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaEnterpriseProvider(_appCheckSiteKey),
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
  } catch (e) {
    debugPrint('Yonten: App Check not active ($e)');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only on phones and tablets (Phase 11). On the web the app is
  // a centered column at any window shape.
  if (!kIsWeb) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
  final store = await HiveStore.open();
  final firebase = await _connect();
  runApp(YontenRoot(
    store: store,
    firebase: firebase,
    status: firebase
        ? 'Firebase${_useEmulators ? ' (emulators)' : ''}'
        : 'Local mode (Firebase unavailable)',
  ));
}

/// Starts Firebase. Signing in happens on the welcome screen (D76). Any
/// failure falls back to local mode: the app still opens and saves
/// progress on the device (AGENTS.md: unconfigured services never break
/// the screen).
Future<bool> _connect() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await _activateAppCheck();
    final db = FirebaseFirestore.instance;
    if (_useEmulators) {
      final host = defaultTargetPlatform == TargetPlatform.android && !kIsWeb
          ? '10.0.2.2'
          : 'localhost';
      db.useFirestoreEmulator(host, 8085);
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      functionsInstance().useFunctionsEmulator(host, 5001);
      await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    }
    // Offline cache on every platform, including web (spec §7).
    db.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    return true;
  } catch (e) {
    debugPrint('Yonten: starting in local mode ($e)');
    return false;
  }
}
