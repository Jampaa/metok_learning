import 'package:flutter/material.dart';

import '../../services/session.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_surface.dart';
import '../../widgets/yonten_sprite.dart';

/// Shown whenever nobody is signed in (D76): sign in with Google or email,
/// or play as a guest. Signing in keeps a child's words on any device; a
/// guest's words stay with this device's guest account.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.session});

  final Session session;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showEmail = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      // The app switches to the signed-in screens by itself.
    } catch (e) {
      if (mounted) setState(() => _error = describeAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
          children: [
            const Center(child: YontenSprite(size: 150, waveOnMount: true)),
            const SizedBox(height: 12),
            Text('Yonten', textAlign: TextAlign.center, style: YText.heading(40)),
            Text('ཡོན་ཏན།', textAlign: TextAlign.center,
                style: YText.tibetan(24, color: YColors.maroon)),
            const SizedBox(height: 6),
            Text('Find things around you and learn their Tibetan names.',
                textAlign: TextAlign.center, style: YText.text(17, color: YColors.mutedStrong)),
            const SizedBox(height: 28),
            ToyButton(
              semanticLabel: 'Sign in with Google',
              label: 'Sign in with Google',
              color: YColors.white,
              expand: true,
              onPressed: _busy ? null : () => _run(s.google),
            ),
            const SizedBox(height: 12),
            ToyButton(
              semanticLabel: 'Sign in with email',
              label: 'Sign in with email',
              color: YColors.white,
              expand: true,
              onPressed: _busy ? null : () => setState(() => _showEmail = !_showEmail),
            ),
            if (_showEmail) ...[
              const SizedBox(height: 12),
              ToySurface(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    TextField(
                      key: const ValueKey('password'),
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(labelText: 'Password'),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: ToyButton(
                            semanticLabel: 'Sign in',
                            label: 'Sign in',
                            onPressed: _busy
                                ? null
                                : () => _run(() => s.email(_email.text, _password.text, create: false)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ToyButton(
                            semanticLabel: 'Create an account',
                            label: 'Create account',
                            color: YColors.white,
                            onPressed: _busy
                                ? null
                                : () => _run(() => s.email(_email.text, _password.text, create: true)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            ToyButton(
              semanticLabel: 'Play as a guest',
              label: 'Play as a guest',
              color: YColors.yellow,
              expand: true,
              onPressed: _busy ? null : () => _run(s.guest),
            ),
            const SizedBox(height: 8),
            Text('As a guest, words are saved on this device. A grown-up can sign in later to keep them.',
                textAlign: TextAlign.center, style: YText.text(14, color: YColors.mutedStrong)),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(_error!, textAlign: TextAlign.center,
                    style: YText.text(16, color: YColors.ink, bold: true)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
