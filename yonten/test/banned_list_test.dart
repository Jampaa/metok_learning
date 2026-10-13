import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Spec §4 "Banned": gradients, glows, frosted glass, soft shadows, emoji,
/// uppercase letter-spaced labels and Material default icons. This scans
/// every source file so the rule can't quietly regress.
void main() {
  final sources = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  final banned = <String, RegExp>{
    'Material/Cupertino icons': RegExp(r'\bIcons\.|CupertinoIcons|cupertino_icons'),
    'gradients': RegExp(r'Gradient\s*\('),
    'soft shadows / glows': RegExp(r'BoxShadow|boxShadow|Shadow\s*\(|elevation:\s*[1-9]'),
    'frosted glass / blur': RegExp(r'BackdropFilter|ImageFilter\.blur'),
    'uppercase labels': RegExp(r'toUpperCase\(\)'),
    'letter-spaced labels': RegExp(r'letterSpacing'),
    // Emoji and pictographs (Tibetan script is fine).
    'emoji': RegExp(
        r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{1F000}-\u{1F2FF}\u{FE0F}]',
        unicode: true),
  };

  for (final entry in banned.entries) {
    test('no ${entry.key} in lib/', () {
      final hits = <String>[];
      for (final f in sources) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (entry.value.hasMatch(line)) hits.add('${f.path}:${i + 1}: ${line.trim()}');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });
  }

  test('Material icon font is not bundled', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('uses-material-design: false'));
  });
}
