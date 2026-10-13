import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/curriculum_providers.dart';
import '../data/local_store.dart';
import '../features/welcome/welcome_screen.dart';
import '../services/session.dart';
import '../theme/layout.dart';
import '../theme/text.dart';
import 'app.dart';

/// Chooses between the welcome screen and the app (D76). With Firebase, it
/// follows the signed-in user: nobody signed in shows the welcome screen,
/// and each account gets a fresh app state (a new ProviderScope), so one
/// child never sees another's words. Without Firebase (local mode) the
/// app opens straight away on the device.
class YontenRoot extends StatefulWidget {
  const YontenRoot({super.key, required this.store, required this.firebase, this.status});

  final KeyValueStore store;
  final bool firebase;
  final String? status;

  @override
  State<YontenRoot> createState() => _YontenRootState();
}

class _YontenRootState extends State<YontenRoot> {
  StreamSubscription<User?>? _sub;
  bool _ready = false;
  String? _uid;

  @override
  void initState() {
    super.initState();
    if (!widget.firebase) {
      _ready = true;
      return;
    }
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted) {
        setState(() {
          _ready = true;
          _uid = u?.uid;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const ColoredBox(color: Color(0xFFF7F9FA));
    if (widget.firebase && _uid == null) {
      return MaterialApp(
        title: 'Yonten',
        debugShowCheckedModeBanner: false,
        theme: yontenTheme(),
        builder: (context, child) => AppFrame(child: child!),
        home: WelcomeScreen(session: Session(FirebaseAuth.instance, widget.store)),
      );
    }
    return ProviderScope(
      key: ValueKey(_uid ?? 'local'),
      overrides: [
        backendProvider.overrideWithValue(
            Backend(store: widget.store, firebase: widget.firebase, uid: _uid)),
      ],
      child: YontenApp(status: widget.status),
    );
  }
}
