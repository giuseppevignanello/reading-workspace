import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/l10n/messages.dart';

void main() {
  test('text labels cover all four languages without changing lookup keys', () {
    const labels = {
      'en': 'Texts',
      'it': 'Testi',
      'ca': 'Textos',
      'es': 'Textos',
    };
    for (final entry in labels.entries) {
      expect(translate(entry.key, 'Sources'), entry.value);
    }
    expect(translate('en', 'All saved sources'), 'All saved texts');
    expect(translate('it', 'All saved sources'), 'Tutti i testi salvati');
    expect(translate('ca', 'All saved sources'), 'Tots els textos desats');
    expect(translate('es', 'All saved sources'), 'Todos los textos guardados');
    for (final translations in messages.values) {
      for (final text in translations) {
        expect(
          RegExp(
            r'\b(fonti|fonts|fuentes)\b',
            caseSensitive: false,
          ).hasMatch(text),
          isFalse,
          reason: text,
        );
      }
    }
    // Authored titles and placeholders remain verbatim.
    expect(
      translate('it', '{v0} — notes', ['Fonti e Sources']),
      'Fonti e Sources — note',
    );
  });
}
