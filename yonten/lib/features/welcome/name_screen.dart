import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/curriculum_providers.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/yonten_sprite.dart';

/// Asks the child's name once, after signing in or choosing guest (D76).
/// The Me tab shows it instead of "Explorer". A grown-up can change it
/// later in Parent Settings.
class NameScreen extends ConsumerStatefulWidget {
  const NameScreen({super.key});

  @override
  ConsumerState<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends ConsumerState<NameScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await ref.read(userDataProvider).updateName(name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
          children: [
            const Center(child: YontenSprite(size: 140, waveOnMount: true)),
            const SizedBox(height: 16),
            Text('What’s your name?', textAlign: TextAlign.center, style: YText.heading(32)),
            const SizedBox(height: 6),
            Text('A grown-up can help type it.',
                textAlign: TextAlign.center, style: YText.text(16, color: YColors.mutedStrong)),
            const SizedBox(height: 24),
            TextField(
              key: const ValueKey('child-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textAlign: TextAlign.center,
              style: YText.heading(26),
              maxLength: 24,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(hintText: 'Name', counterText: ''),
            ),
            const SizedBox(height: 20),
            ToyButton(
              semanticLabel: 'Save my name',
              label: 'Let’s go!',
              color: YColors.yellow,
              expand: true,
              onPressed: _name.text.trim().isEmpty ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
