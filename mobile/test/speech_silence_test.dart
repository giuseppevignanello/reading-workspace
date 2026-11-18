import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/speech_silence.dart';

void main() {
  test(
    'limits boundary padding while preserving speech and internal pauses',
    () {
      final samples = Float32List(2000);
      samples[700] = 0.1;
      samples[1300] = -0.1;
      final trimmed = trimSpeechPadding(samples, 1000);
      expect(trimmed.length, 681);
      expect(trimmed[40], closeTo(0.1, 0.00001));
      expect(trimmed[640], closeTo(-0.1, 0.00001));
      expect(trimmed.sublist(41, 640), everyElement(0));
    },
  );
  test('keeps all-silent and short unpadded audio intact', () {
    final silence = Float32List(100);
    expect(trimSpeechPadding(silence, 1000), same(silence));
    final short = Float32List.fromList([0.1, 0, -0.1]);
    expect(trimSpeechPadding(short, 1000), orderedEquals(short));
  });
}
