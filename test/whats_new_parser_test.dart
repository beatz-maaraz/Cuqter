import 'package:cuqter/data/app_release_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseWhatsNewNotes', () {
    test(
      'extracts leading emojis from raw multiline string into separate items',
      () {
        const raw = '''
🚀 Faster app startup
🛡️ Improved security checks
Plain update item
- • Bullet item cleaned
''';

        final parsed = parseWhatsNewNotes(raw);
        expect(parsed.length, 4);
        expect(parsed[0].emoji, '🚀');
        expect(parsed[0].text, 'Faster app startup');
        expect(parsed[1].emoji, '🛡️');
        expect(parsed[1].text, 'Improved security checks');
        expect(parsed[2].emoji, isNull);
        expect(parsed[2].text, 'Plain update item');
        expect(parsed[3].emoji, isNull);
        expect(parsed[3].text, 'Bullet item cleaned');
      },
    );

    test('parses List<String> and handles empty input gracefully', () {
      final listParsed = parseWhatsNewNotes([
        '✨ New monochrome UI',
        '🔒 Two-Step Verification support',
      ]);
      expect(listParsed.length, 2);
      expect(listParsed[0].emoji, '✨');
      expect(listParsed[0].text, 'New monochrome UI');
      expect(listParsed[1].emoji, '🔒');
      expect(listParsed[1].text, 'Two-Step Verification support');

      final emptyParsed = parseWhatsNewNotes('   \n  ');
      expect(emptyParsed.length, 1);
      expect(emptyParsed[0].text, isNotEmpty);
    });

    test('splits single-line Remote Config text at every emoji boundary', () {
      const singleLine =
          "What's New in Cuqter  📱 In-App Update System  ✨ Seamless In-App Updates: Download directly.🔒 Dedicated Update Screen: Locked when forced.";

      final parsed = parseWhatsNewNotes(singleLine);
      expect(parsed.length, 4);
      expect(parsed[0].emoji, isNull);
      expect(parsed[0].text, "What's New in Cuqter");
      expect(parsed[1].emoji, '📱');
      expect(parsed[1].text, 'In-App Update System');
      expect(parsed[2].emoji, '✨');
      expect(parsed[2].text, 'Seamless In-App Updates: Download directly.');
      expect(parsed[3].emoji, '🔒');
      expect(parsed[3].text, 'Dedicated Update Screen: Locked when forced.');
    });
  });
}
