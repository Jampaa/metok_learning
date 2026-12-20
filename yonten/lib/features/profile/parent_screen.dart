import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/curriculum_providers.dart';
import '../../data/models/user_profile.dart';
import '../../services/account_linker.dart';
import '../../services/data_deletion.dart';
import '../../services/providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_card.dart';

/// Parent Settings (spec §5 Me), behind the hold-to-unlock button: the
/// child's name, account linking, daily goal and sound.
class ParentScreen extends ConsumerStatefulWidget {
  const ParentScreen({super.key});

  @override
  ConsumerState<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends ConsumerState<ParentScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _answer = TextEditingController();
  String? _message;
  bool _busy = false;
  bool _nameLoaded = false;

  // Parental gate (Phase 11b): after the hold, a grown-up answers a
  // multiplication question before anything else is shown.
  bool _unlocked = false;
  final _random = Random();
  late (int, int) _question = _newQuestion();
  String? _gateHint;

  (int, int) _newQuestion() => (3 + _random.nextInt(7), 3 + _random.nextInt(7));

  void _checkAnswer() {
    final (a, b) = _question;
    if (int.tryParse(_answer.text.trim()) == a * b) {
      setState(() => _unlocked = true);
    } else {
      setState(() {
        _question = _newQuestion();
        _gateHint = 'Not quite. Here is another one.';
      });
    }
    _answer.clear();
  }

  @override
  void dispose() {
    _name.dispose();
    _answer.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _link(Future<String> Function() action) async {
    setState(() => _busy = true);
    final msg = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = msg;
    });
  }

  Future<void> _confirmThen(
    String title,
    String body,
    String action,
    Future<String> Function() run,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ToyCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: YText.heading(22)),
              const SizedBox(height: 8),
              Text(body, style: YText.text(16)),
              const SizedBox(height: 16),
              ToyButton(
                semanticLabel: action,
                label: action,
                color: YColors.maroonTint,
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 10),
              ToyButton(
                semanticLabel: 'Cancel',
                label: 'Cancel',
                color: YColors.white,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final msg = await run();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = msg;
    });
  }

  Widget _gate(BuildContext context) {
    final (a, b) = _question;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 52,
                  child: ToyButton(
                    semanticLabel: 'Close parent settings',
                    color: YColors.white,
                    circle: true,
                    padding: EdgeInsets.zero,
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(Routes.me),
                    child: const InkIcon(InkGlyph.close, size: 28),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Grown-ups only', style: YText.heading(28)),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _Section(
              title: 'What is $a × $b?',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _answer,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: YText.text(20),
                    decoration: _input('Answer'),
                    onSubmitted: (_) => _checkAnswer(),
                  ),
                  const SizedBox(height: 12),
                  ToyButton(
                    semanticLabel: 'Check the answer',
                    label: 'Continue',
                    expand: true,
                    onPressed: _checkAnswer,
                  ),
                  if (_gateHint != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _gateHint!,
                      style: YText.text(15, color: YColors.mutedStrong),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) return _gate(context);
    final profile = ref.watch(profileProvider).value ?? const UserProfile();
    final repo = ref.watch(userDataProvider);
    final linker = ref.watch(accountLinkerProvider);
    final settings = profile.settings;
    if (!_nameLoaded && ref.watch(profileProvider).hasValue) {
      _nameLoaded = true;
      _name.text = profile.displayName == 'Explorer' ? '' : profile.displayName;
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 52,
                  child: ToyButton(
                    semanticLabel: 'Close parent settings',
                    color: YColors.white,
                    circle: true,
                    padding: EdgeInsets.zero,
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go(Routes.me),
                    child: const InkIcon(InkGlyph.close, size: 28),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Parent Settings', style: YText.heading(28)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _AccountSection(),
            _Section(
              title: "Child's name",
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 24,
                      style: YText.text(18),
                      decoration: _input('e.g. Tenzin'),
                      onSubmitted: (v) => repo.updateName(v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ToyButton(
                    semanticLabel: 'Save name',
                    label: 'Save',
                    onPressed: () {
                      repo.updateName(_name.text);
                      FocusScope.of(context).unfocus();
                      setState(() => _message = 'Name saved.');
                    },
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Account',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    linker.status,
                    style: YText.text(15, color: YColors.mutedStrong),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Linking keeps all progress, words and photos, and lets you '
                    'restore them on another device.',
                    style: YText.text(14, color: YColors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (linker.available && !linker.linked) ...[
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ToyButton(
                          semanticLabel: 'Link a Google account',
                          label: 'Link Google',
                          color: YColors.white,
                          onPressed: _busy
                              ? null
                              : () => _link(linker.linkGoogle),
                        ),
                        ToyButton(
                          semanticLabel: 'Link an Apple account',
                          label: 'Link Apple',
                          color: YColors.white,
                          onPressed: _busy
                              ? null
                              : () => _link(linker.linkApple),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      style: YText.text(16),
                      decoration: _input('Parent email'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      style: YText.text(16),
                      decoration: _input('Password (6+ characters)'),
                    ),
                    const SizedBox(height: 10),
                    ToyButton(
                      semanticLabel: 'Link with email',
                      label: 'Link email',
                      expand: true,
                      onPressed: _busy
                          ? null
                          : () => _link(
                              () =>
                                  linker.linkEmail(_email.text, _password.text),
                            ),
                    ),
                  ],
                ],
              ),
            ),
            _Section(
              title: 'Daily goal',
              child: Row(
                children: [
                  _Step(
                    label: 'Fewer things to find each day',
                    text: '−',
                    onTap: settings.dailyGoal > 1
                        ? () => repo.updateSettings(
                            UserSettings(
                              sound: settings.sound,
                              dailyGoal: settings.dailyGoal - 1,
                            ),
                          )
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      'Find ${settings.dailyGoal} ${settings.dailyGoal == 1 ? 'thing' : 'things'} a day',
                      textAlign: TextAlign.center,
                      style: YText.label(18),
                    ),
                  ),
                  _Step(
                    label: 'More things to find each day',
                    text: '+',
                    onTap: settings.dailyGoal < 10
                        ? () => repo.updateSettings(
                            UserSettings(
                              sound: settings.sound,
                              dailyGoal: settings.dailyGoal + 1,
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
            _Section(
              title: 'Sound',
              child: ToyButton(
                semanticLabel: settings.sound
                    ? 'Sound is on. Tap to turn off'
                    : 'Sound is off. Tap to turn on',
                label: settings.sound ? 'Sound: on' : 'Sound: off',
                color: settings.sound ? YColors.sky : YColors.white,
                expand: true,
                onPressed: () => repo.updateSettings(
                  UserSettings(
                    sound: !settings.sound,
                    dailyGoal: settings.dailyGoal,
                  ),
                ),
              ),
            ),
            _Section(
              title: "Your child's data",
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Yonten keeps every photo your child takes, so each word '
                    'card shows their own picture. You can delete them at any time.',
                    style: YText.text(14, color: YColors.muted),
                  ),
                  const SizedBox(height: 12),
                  ToyButton(
                    semanticLabel: 'Delete all photos',
                    label: 'Delete all photos',
                    color: YColors.white,
                    expand: true,
                    onPressed: _busy
                        ? null
                        : () => _confirmThen(
                            'Delete all photos?',
                            'Every photo is removed from this device and the cloud. '
                                'Words stay in the Backpack without pictures.',
                            'Delete photos',
                            ref.read(dataDeletionProvider).deletePhotos,
                          ),
                  ),
                  const SizedBox(height: 10),
                  ToyButton(
                    semanticLabel: 'Delete everything',
                    label: 'Delete everything',
                    color: YColors.maroonTint,
                    expand: true,
                    onPressed: _busy
                        ? null
                        : () => _confirmThen(
                            'Delete everything?',
                            'All progress, words, stickers, photos and the account '
                                'are deleted. This cannot be undone.',
                            'Delete everything',
                            ref.read(dataDeletionProvider).deleteEverything,
                          ),
                  ),
                ],
              ),
            ),
            if (_message != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _message!,
                  textAlign: TextAlign.center,
                  style: YText.text(16, bold: true),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static InputDecoration _input(String hint) => InputDecoration(
    hintText: hint,
    counterText: '',
    filled: true,
    fillColor: YColors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: YColors.ink, width: 2),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: YColors.ink, width: 2),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: YColors.skyDark, width: 2.5),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: ToyCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: YText.heading(20)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.text, required this.onTap});

  final String label;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 52,
    child: ToyButton(
      semanticLabel: label,
      label: text,
      color: YColors.white,
      circle: true,
      padding: EdgeInsets.zero,
      onPressed: onTap,
    ),
  );
}

/// Who is signed in, and signing out (D76). After signing out the app
/// shows the welcome screen.
class _AccountSection extends ConsumerStatefulWidget {
  const _AccountSection();

  @override
  ConsumerState<_AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends ConsumerState<_AccountSection> {
  bool _confirm = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session == null) return const SizedBox.shrink();
    return _Section(
      title: 'Account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(session.description, style: YText.text(17, bold: true)),
          const SizedBox(height: 10),
          if (!_confirm)
            ToyButton(
              semanticLabel: 'Sign out',
              label: 'Sign out',
              color: YColors.white,
              onPressed: () => setState(() => _confirm = true),
            )
          else ...[
            Text(
              session.isGuest
                  ? 'This is a guest account. Signing out loses its words and progress. '
                        'Link an account below first to keep them.'
                  : 'Sign out on this device? Your words stay in your account.',
              style: YText.text(16),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ToyButton(
                    semanticLabel: 'Yes, sign out',
                    label: 'Sign out',
                    color: YColors.maroonTint,
                    onPressed: session.signOut,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ToyButton(
                    semanticLabel: 'Cancel signing out',
                    label: 'Cancel',
                    color: YColors.white,
                    onPressed: () => setState(() => _confirm = false),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
