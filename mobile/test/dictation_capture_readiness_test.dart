import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/dictation_dialog.dart';
import 'package:mobile/audio/dictation_language.dart';

import 'local_speech_test.dart' show FakeSpeech;

void main() {
  for (final feedbackFails in [false, true]) {
    testWidgets(
      'capture cue follows readiness, feedback failure=$feedbackFails',
      (tester) async {
        final bridge = FakeSpeech()..awaitsReady = true;
        final preferences = DictationLanguage(
          read: () async => 'it-IT',
          write: (_) async {},
        );
        var cues = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              cues++;
              if (feedbackFails) throw PlatformException(code: 'unsupported');
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
          preferences.dispose();
        });
        String? captured;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DictationDialog(
                transport: bridge,
                preferences: preferences,
                inlineCapture: true,
                onCaptured: (text) => captured = text,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final token = bridge.session('dictate');
        expect(cues, 0);
        expect(find.text('Listening…'), findsNothing);
        bridge.controller.add({'type': 'dictationReady', 'session': 'old'});
        await tester.pump();
        expect(cues, 0);
        bridge.controller.add({'type': 'dictationReady', 'session': token});
        await tester.pump();
        expect(cues, 1);
        expect(find.text('Listening…'), findsOneWidget);
        bridge.controller.add({'type': 'dictationReady', 'session': token});
        bridge.controller.add({
          'type': 'transcript',
          'session': token,
          'text': 'Le prime parole',
          'final': false,
        });
        await tester.tap(find.text('Finish dictation'));
        bridge.controller.add({
          'type': 'transcript',
          'session': token,
          'text': 'Le prime parole restano nella nota.',
          'final': true,
        });
        await tester.pump();
        expect(cues, 1);
        expect(captured, 'Le prime parole restano nella nota.');
        await tester.pumpWidget(const SizedBox());
        await bridge.controller.close();
      },
    );
  }
}
