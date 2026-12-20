import 'package:flutter/material.dart';

import '../../data/local_store.dart';
import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/toy_button.dart';
import '../../widgets/toy_surface.dart';
import '../../widgets/yonten_sprite.dart';
import 'legal_screen.dart';

/// The beta notice for grown-ups (D79), shown on a device's first open
/// and again whenever [betaNoticeVersion] goes up (bump it when the
/// notice or the terms change in a way people should see).
const betaNoticeVersion = 1;
const betaNoticeKey = 'betaNoticeSeen';

bool betaNoticeSeen(KeyValueStore store) =>
    store.read(betaNoticeKey) == betaNoticeVersion;

Future<void> markBetaNoticeSeen(KeyValueStore store) =>
    store.write(betaNoticeKey, betaNoticeVersion);

class BetaNoticeScreen extends StatelessWidget {
  const BetaNoticeScreen({
    super.key,
    required this.onOpen,
    this.onAccept,
    this.onClose,
  });

  /// Opens the Terms or the Privacy Policy.
  final void Function(LegalDoc doc) onOpen;

  /// First open: the "I understand" button.
  final VoidCallback? onAccept;

  /// Reopened from Me: a close button instead.
  final VoidCallback? onClose;

  static const points = [
    'This is a test version. Things may change or break, and progress could be lost.',
    'AI (Google Gemini) names the objects in photos. It can get them wrong.',
    "When Monlam's dictionary has no word, Monlam's AI (Melong) suggests one. "
        'These words may be wrong until a fluent speaker checks them.',
    'Please check words with a fluent Tibetan speaker or teacher, and email '
        'us any mistakes: $legalContactEmail',
  ];

  @override
  Widget build(BuildContext context) {
    final body = YText.text(16);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            if (onClose != null)
              Align(
                alignment: Alignment.centerLeft,
                child: SizedBox.square(
                  dimension: 52,
                  child: ToyButton(
                    semanticLabel: 'Close',
                    color: YColors.white,
                    circle: true,
                    padding: EdgeInsets.zero,
                    onPressed: onClose,
                    child: const InkIcon(InkGlyph.close, size: 28),
                  ),
                ),
              ),
            const Center(
              child: YontenSprite(pose: YontenPose.think, size: 110),
            ),
            const SizedBox(height: 8),
            Text(
              'For grown-ups',
              textAlign: TextAlign.center,
              style: YText.label(16, color: YColors.maroon),
            ),
            Semantics(
              header: true,
              child: Text(
                'Yonten is in beta',
                textAlign: TextAlign.center,
                style: YText.heading(30),
              ),
            ),
            const SizedBox(height: 16),
            ToySurface(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final p in points)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 20, child: Text('•', style: body)),
                          Expanded(child: Text(p, style: body)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              onAccept != null
                  ? 'By tapping "I understand", a parent or guardian agrees to '
                        'the Terms of Use and Privacy Policy.'
                  : 'Using Yonten means agreeing to the Terms of Use and '
                        'Privacy Policy.',
              textAlign: TextAlign.center,
              style: YText.text(15, color: YColors.mutedStrong),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final doc in LegalDoc.values)
                  TextButton(
                    onPressed: () => onOpen(doc),
                    child: Text(
                      doc.title,
                      style: YText.text(15, color: YColors.skyText, bold: true),
                    ),
                  ),
              ],
            ),
            if (onAccept != null) ...[
              const SizedBox(height: 12),
              ToyButton(
                semanticLabel: 'I understand',
                label: 'I understand',
                color: YColors.yellow,
                expand: true,
                onPressed: onAccept,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
