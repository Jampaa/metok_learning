import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/local_store.dart';

/// Signing in, playing as a guest and signing out (D76). The app shows the
/// welcome screen whenever nobody is signed in, and restarts its state for
/// each new account, so one child never sees another's data.
class Session {
  Session(this._auth, this._store);

  final FirebaseAuth _auth;
  final KeyValueStore _store;

  User? get user => _auth.currentUser;
  bool get isGuest => user?.isAnonymous ?? true;

  /// e.g. "Signed in as parent@example.com" or "Playing as a guest".
  String get description {
    final u = user;
    if (u == null) return 'Not signed in';
    if (u.isAnonymous) return 'Playing as a guest';
    return 'Signed in as ${u.email ?? u.displayName ?? 'a grown-up'}';
  }

  Future<void> guest() => _auth.signInAnonymously();

  Future<void> google() async {
    final provider = GoogleAuthProvider();
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  Future<void> email(String email, String password, {required bool create}) async {
    if (create) {
      await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    } else {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    }
  }

  /// Signs out. The device copies that belong to this account (cached
  /// profile, scans and photo uploads still waiting) are cleared so they
  /// can't end up in the next child's account.
  Future<void> signOut() async {
    for (final key in [StoreKeys.profileCache, StoreKeys.scanQueue, StoreKeys.photoUploads]) {
      await _store.remove(key);
    }
    await _auth.signOut();
  }
}

/// A sign-in error in words a grown-up can act on.
String describeAuthError(Object e) {
  final code = e is FirebaseAuthException ? e.code : '';
  return switch (code) {
    'invalid-email' => 'That email address doesn’t look right.',
    'user-not-found' || 'invalid-credential' || 'wrong-password' =>
      'That email and password don’t match. Check them, or create an account.',
    'email-already-in-use' => 'There’s already an account with that email. Sign in instead.',
    'weak-password' => 'Please use a password of at least 6 characters.',
    'operation-not-allowed' =>
      'This sign-in method isn’t switched on yet (Firebase console, Authentication).',
    'popup-closed-by-user' || 'cancelled-popup-request' => 'Sign-in was cancelled.',
    'network-request-failed' => 'No internet connection. Try again, or play as a guest.',
    _ => 'Something went wrong signing in. Please try again.',
  };
}
