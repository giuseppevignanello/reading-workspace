import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/speech_copy.dart';
import 'package:mobile/l10n/app_language.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/l10n/messages.dart';

void main() {
  test(
    'language matching uses phone order, region variants and English fallback',
    () {
      expect(
        AppLanguage.resolve([const Locale('es', 'MX'), const Locale('it')]),
        const Locale('es'),
      );
      expect(
        AppLanguage.resolve([const Locale('fr'), const Locale('ca', 'ES')]),
        const Locale('ca'),
      );
      expect(
        AppLanguage.resolve([const Locale('it', 'CH')]),
        const Locale('it'),
      );
      expect(AppLanguage.resolve([const Locale('de')]), const Locale('en'));
      expect(AppLanguage.resolve([]), const Locale('en'));
    },
  );

  test(
    'choice survives reload and invalid storage safely returns to phone',
    () async {
      String? saved;
      AppLanguage preferences() =>
          AppLanguage(read: () async => saved, write: (v) async => saved = v);
      final first = preferences();
      expect(first.value, 'system');
      await first.choose('ca');
      final next = preferences();
      await next.load();
      expect(next.value, 'ca');
      await next.choose('system');
      await first.load();
      expect(first.value, 'system');
      saved = 'invalid';
      await first.load();
      expect(first.value, 'system');
      expect(() => first.choose('fr'), throwsArgumentError);
    },
  );

  test('late startup reads cannot override a manual selection; failed writes can retry', () async {
    final oldRead = Completer<String?>();
    var writes = 0;
    final preferences = AppLanguage(
      read: () => oldRead.future,
      write: (value) async {
        if (++writes == 1) throw StateError('disk unavailable');
      },
    );
    final loading = preferences.load();
    await expectLater(preferences.choose('it'), throwsStateError);
    expect(preferences.value, 'it');
    oldRead.complete('es');
    await loading;
    expect(preferences.value, 'it');
    await preferences.choose('ca');
    expect(writes, 2);
    expect(preferences.value, 'ca');
  });

  test('all bundled translations retain placeholders and do not interpret inserted content', () {
    Set<String> placeholders(String s) =>
        RegExp(r'\{v\d+\}').allMatches(s).map((m) => m[0]!).toSet();
    for (final entry in messages.entries) {
      expect(entry.value.length, 3, reason: entry.key);
      for (final translation in entry.value) {
        expect(translation.trim(), isNotEmpty, reason: entry.key);
        expect(
          placeholders(translation),
          placeholders(entry.key),
          reason: entry.key,
        );
      }
    }
    expect(translate('ca', 'Page {v0}', ['😀 {v1}']), 'Pàgina 😀 {v1}');
    expect(translate('fr', 'Settings'), 'Settings');
    expect(SpeechCopy('ca').text('save_note'), 'Desa la nota');
    expect(SpeechCopy('it').text('listen'), 'Ascolta offline');
  });
}
