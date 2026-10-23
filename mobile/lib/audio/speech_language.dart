import 'native_speech.dart';
import 'speech_copy.dart';

String speechLanguageLabel(String locale) => locale == 'auto'
    ? SpeechCopy().text('auto_language')
    : speechLocales[locale] ?? locale;

bool sameSpeechLanguage(String left, String right) =>
    left.split('-').first.toLowerCase() == right.split('-').first.toLowerCase();

List<SpeechVoice> voicesForLanguage(List<SpeechVoice> voices, String locale) {
  final matching = voices
      .where((v) => sameSpeechLanguage(locale, v.locale))
      .toList();
  matching.sort((a, b) {
    final exactA = a.locale.toLowerCase() == locale.toLowerCase();
    final exactB = b.locale.toLowerCase() == locale.toLowerCase();
    return exactA == exactB
        ? 0
        : exactA
        ? -1
        : 1;
  });
  return matching;
}
