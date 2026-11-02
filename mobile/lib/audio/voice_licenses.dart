import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _registered = false;
void registerVoiceLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    for (final entry in const {
      'Reading voice credits and source notices': 'VOICE-NOTICES.txt',
      'sherpa-onnx': 'sherpa-onnx-Apache-2.0.txt',
      'eSpeak NG': 'espeak-ng-GPL-3.0.txt',
      'ONNX Runtime': 'onnxruntime-MIT.txt',
    }.entries) {
      yield LicenseEntryWithLineBreaks([
        entry.key,
      ], await rootBundle.loadString('assets/licenses/${entry.value}'));
    }
  });
}
