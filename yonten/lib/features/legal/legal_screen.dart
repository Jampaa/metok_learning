import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/colors.dart';
import '../../theme/text.dart';
import '../../widgets/ink_icons.dart';
import '../../widgets/toy_button.dart';

/// The Terms of Use and Privacy Policy (D79). The text lives in
/// `assets/legal/*.md`, the one copy shown in the app and at
/// yonten.web.app/terms and /privacy.
enum LegalDoc {
  terms('terms', 'Terms of Use'),
  privacy('privacy', 'Privacy Policy');

  const LegalDoc(this.file, this.title);

  final String file;
  final String title;

  String get asset => 'assets/legal/$file.md';

  /// The page a web address opens directly ("/privacy"), if any.
  static LegalDoc? fromPath(String path) {
    final p = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    for (final d in values) {
      if (p == '/${d.file}') return d;
    }
    return null;
  }
}

/// Contact shown on the legal pages and the beta notice.
const legalContactEmail = 'jampa2and22@gmail.com';

enum LegalBlockKind { heading, bullet, numbered, paragraph }

class LegalBlock {
  const LegalBlock(this.kind, this.text, {this.number});

  final LegalBlockKind kind;
  final String text;

  /// For [LegalBlockKind.numbered].
  final int? number;
}

final _numbered = RegExp(r'^(\d+)\.\s+(.*)$');

/// The small slice of Markdown the legal files use: `#` (the title,
/// skipped: the header shows it), `##`, `- ` bullets, `1. ` steps and
/// paragraphs. Lines of one paragraph keep their line breaks.
List<LegalBlock> parseLegal(String source) {
  final blocks = <LegalBlock>[];
  final para = <String>[];
  void flush() {
    if (para.isEmpty) return;
    blocks.add(LegalBlock(LegalBlockKind.paragraph, para.join('\n')));
    para.clear();
  }

  for (final raw in source.split('\n')) {
    final line = raw.trimRight();
    if (line.isEmpty) {
      flush();
    } else if (line.startsWith('## ')) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.heading, line.substring(3)));
    } else if (line.startsWith('# ')) {
      flush();
    } else if (line.startsWith('- ')) {
      flush();
      blocks.add(LegalBlock(LegalBlockKind.bullet, line.substring(2)));
    } else if (_numbered.firstMatch(line) case final m?) {
      flush();
      blocks.add(
        LegalBlock(
          LegalBlockKind.numbered,
          m.group(2)!,
          number: int.parse(m.group(1)!),
        ),
      );
    } else {
      para.add(line);
    }
  }
  flush();
  return blocks;
}

/// `**bold**` runs within a line.
TextSpan legalSpan(String text, TextStyle base) {
  final parts = text.split('**');
  return TextSpan(
    children: [
      for (var i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty)
          TextSpan(
            text: parts[i],
            style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w700) : base,
          ),
    ],
  );
}

/// One legal page. [onClose] null (the page opened straight from its web
/// address) hides the close button.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.doc, this.onClose});

  final LegalDoc doc;
  final VoidCallback? onClose;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late final Future<List<LegalBlock>> _blocks = rootBundle
      .loadString(widget.doc.asset)
      .then(parseLegal);

  @override
  Widget build(BuildContext context) {
    final body = YText.text(16);
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<LegalBlock>>(
          future: _blocks,
          builder: (context, snap) {
            final blocks = snap.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Row(
                  children: [
                    SizedBox.square(
                      dimension: 52,
                      child: widget.onClose == null
                          ? null
                          : ToyButton(
                              semanticLabel: 'Close',
                              color: YColors.white,
                              circle: true,
                              padding: EdgeInsets.zero,
                              onPressed: widget.onClose,
                              child: const InkIcon(InkGlyph.close, size: 28),
                            ),
                    ),
                    Expanded(
                      child: Text(
                        widget.doc.title,
                        textAlign: TextAlign.center,
                        style: YText.heading(26),
                      ),
                    ),
                    const SizedBox.square(dimension: 52),
                  ],
                ),
                const SizedBox(height: 16),
                if (snap.hasError)
                  Text(
                    "This page couldn't load. Please email $legalContactEmail "
                    'for a copy.',
                    style: body,
                  )
                else if (blocks == null)
                  const SizedBox.shrink()
                else
                  for (final b in blocks) _block(b, body),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _block(LegalBlock b, TextStyle body) {
    switch (b.kind) {
      case LegalBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Semantics(
            header: true,
            child: Text(b.text, style: YText.heading(20)),
          ),
        );
      case LegalBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text.rich(legalSpan(b.text, body)),
        );
      case LegalBlockKind.bullet:
      case LegalBlockKind.numbered:
        return Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  b.kind == LegalBlockKind.bullet ? '•' : '${b.number}.',
                  style: body,
                ),
              ),
              Expanded(child: Text.rich(legalSpan(b.text, body))),
            ],
          ),
        );
    }
  }
}
