import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/dictation_dialog.dart';
import 'package:mobile/audio/dictation_language.dart';
import 'package:mobile/audio/dictation_language_setting.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/speech_language.dart';

class _Inventory implements SpeechTransport {
  final stream = StreamController<Map<String, dynamic>>.broadcast();
  final calls = <(String, Map<String, dynamic>?)>[];
  @override
  Stream<Map<String, dynamic>> get events => stream.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async {
    calls.add((method, args));
    if (method == 'voices') {
      return [
        {'id': 'samsung::it', 'name': 'Samsung Italian', 'locale': 'it-IT'},
        {'id': 'google::it', 'name': 'Google Italian', 'locale': 'it-IT'},
        {'id': 'google::de', 'name': 'German', 'locale': 'de-DE'},
      ];
    }
    if (method == 'dictationLanguages') return ['it-IT', 'ja-JP'];
    if (method == 'dictationAvailable') return true;
    return null;
  }
}

class _IncompleteInventory extends _Inventory {
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async {
    if (method == 'voices') return <Map<String, String>>[];
    if (method == 'dictationLanguages') return ['en-US', 'nl-NL', 'pt-PT'];
    if (method == 'speechDiagnostics') {
      return {
        'localRecognition': true,
        'engines': [
          {
            'engine': 'samsung',
            'status': 'ready',
            'voices': [
              {
                'locale': 'it-IT',
                'networkRequired': false,
                'notInstalled': true,
              },
            ],
          },
          {'engine': 'google', 'status': 'unavailable_or_timeout'},
        ],
      };
    }
    return super.call(method, args);
  }
}

void main() {
  testWidgets(
    'incomplete Dutch/Portuguese inventory cannot block manual Italian dictation',
    (tester) async {
      final native = _IncompleteInventory();
      String? saved;
      final preferences = DictationLanguage(
        read: () async => null,
        write: (value) async {
          saved = value;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationLanguageSetting(
              preferences: preferences,
              transport: native,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose another language'));
      await tester.pumpAndSettle();
      expect(find.textContaining('does not confirm'), findsOneWidget);
      await tester.tap(find.text('Italiano'));
      await tester.pumpAndSettle();
      expect(saved, 'it-IT');
      expect(find.text('Italiano'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: native,
              preferences: preferences,
              inlineCapture: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        native.calls.lastWhere((call) => call.$1 == 'dictate').$2!['locale'],
        'it-IT',
      );
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await native.stream.close();
    },
  );

  testWidgets(
    'manual language accepts arbitrary valid tags and rejects invalid input',
    (tester) async {
      final native = _IncompleteInventory();
      final preferences = DictationLanguage(
        read: () async => null,
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationLanguageSetting(
              preferences: preferences,
              transport: native,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose another language'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'bad locale');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Accept'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'ja-JP');
      await tester.pump();
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(preferences.value, 'ja-JP');
      await tester.tap(find.text('Check detected voices'));
      await tester.pumpAndSettle();
      final details = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(details, contains('it-IT'));
      expect(details, contains('"notInstalled": true'));
      expect(details, contains('unavailable_or_timeout'));
      expect(details, isNot(contains('transcript')));
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await native.stream.close();
    },
  );
  test(
    'new installations default to Auto; arbitrary installed locales persist',
    () async {
      String? saved;
      final first = DictationLanguage(
        read: () async => saved,
        write: (v) async {
          saved = v;
        },
      );
      await first.load();
      expect(first.value, 'auto');
      expect(first.hasSavedChoice, false);
      await first.choose('ja-JP');
      final restarted = DictationLanguage(
        read: () async => saved,
        write: (v) async {
          saved = v;
        },
      );
      await restarted.load();
      expect(restarted.value, 'ja-JP');
      expect(restarted.hasSavedChoice, true);
      await restarted.choose('auto');
      expect(saved, 'auto');
      expect(() => restarted.choose('invalid locale'), throwsArgumentError);
      first.dispose();
      restarted.dispose();
    },
  );
  test('Italian detection selects Italian; exact regions rank first; unrelated voices never substitute', () {
    const voices = [
      SpeechVoice('uk', 'UK', 'en-GB'),
      SpeechVoice('us', 'US', 'en-US'),
      SpeechVoice('it', 'Italian', 'it-IT'),
    ];
    expect(voicesForLanguage(voices, 'it').map((v) => v.id), ['it']);
    expect(voicesForLanguage(voices, 'en-US').map((v) => v.id), ['us', 'uk']);
    expect(voicesForLanguage(voices, 'de'), isEmpty);
  });
  testWidgets(
    'picker offers Auto and every installed voice/recognition locale without duplicates',
    (tester) async {
      final native = _Inventory();
      final preferences = DictationLanguage(
        read: () async => null,
        write: (_) async {},
      );
      await preferences.load();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationLanguageSetting(
              preferences: preferences,
              transport: native,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final picker = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      );
      // Open the real menu: all sources are deduplicated by locale.
      expect(picker.initialValue, 'auto');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('Auto · detect language'), findsWidgets);
      expect(find.text('Italiano'), findsOneWidget);
      expect(find.text('de-DE'), findsOneWidget);
      expect(find.text('ja-JP'), findsOneWidget);
      expect(find.text('English (UK)'), findsNothing);
      await tester.tap(find.text('de-DE').last);
      await tester.pumpAndSettle();
      expect(preferences.value, 'de-DE');
      // The same global choice reaches immediate note capture without a per-note picker.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: native,
              preferences: preferences,
              inlineCapture: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        native.calls.lastWhere((c) => c.$1 == 'dictate').$2!['locale'],
        'de-DE',
      );
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await native.stream.close();
    },
  );
  testWidgets(
    'Auto is sent to native recognition without silently becoming English',
    (tester) async {
      final native = _Inventory();
      final preferences = DictationLanguage(
        read: () async => 'auto',
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: native,
              preferences: preferences,
              inlineCapture: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        native.calls.lastWhere((c) => c.$1 == 'dictate').$2!['locale'],
        'auto',
      );
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await native.stream.close();
    },
  );
}
