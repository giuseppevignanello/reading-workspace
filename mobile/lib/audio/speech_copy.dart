import 'dart:ui';

import '../l10n/app_language.dart';
import '../l10n/app_localizations.dart';

/// Interface language follows the app preference, independently of speech locale.
class SpeechCopy {
  final String? _locale;
  SpeechCopy([String? locale]) : _locale = locale;
  String get language => (_locale ?? appLanguage.effectiveLocale.languageCode)
      .split(RegExp('[-_]'))
      .first;
  String text(String key) => translate(language, _english[key] ?? key);
  static const _english = <String, String>{
    "playback_service": "The speech service could not process the request. Try again or check system speech settings.",
    "playback_voice_rejected": "The engine could not activate an installed voice for this language. Refresh voices or check system speech settings.",
    "playback_assets": "The speech engine reports that voice data is not ready. Check the voice download in system speech settings.",
    "playback_output":
        "Audio output failed. Check the speaker or headphones and try again.",
    "playback_audio_focus": "Audio is currently unavailable to the reader. Stop other audio and try again.",
    "playback_synthesis": "The engine could not read this passage with the installed offline voices. Try another voice or check system speech settings.",
    "playback_failed": "Reading stopped or could not start. Try another voice or check system speech settings.",
    "audio_language": "Audio language · all reading and notes",
    "auto_language": "Auto · detect language",
    "audio_language_hint": "Applies throughout the app. Reading voices and dictation packs are installed separately. Auto dictation depends on device support.",
    "detected_language": "Detected language",
    "auto_unavailable": "Could not detect the text language locally. Choose an installed language below.",
    "auto_dictation_unavailable": "Automatic dictation language is unavailable on this device. Choose an installed language in Audio language.",
    "dictation_settings": "System dictation settings",
    "accept": "Accept",
    "local_recognizer_missing": "This device does not expose an on-device speech recognizer to apps. Installed reading voices are separate from dictation. You can still type a note.",
    "text_note": "Text note",
    "speak_note": "Speak note",
    "close_note_actions": "Close note actions",
    "save_note": "Save note",
    "saving": "Saving…",
    "saved_note": "Note saved. You can edit it in your notes.",
    "speech_only_privacy": "Recognition stays on this device and recordings are not saved. Review the text, then accept to save your note.",
    "speech_only_transcript": "Recognized note text",
    "voice_prompt": "Start dictation, then wait for Listening before speaking.",
    "global_language_hint": "Global audio language",
    "voice_note_failed": "Could not save this note. Your transcription is kept here; try again or discard.",
    "dictation_language": "Dictation language · all notes",
    "preferences_unsaved":
        "Language changed for this session, but could not be saved.",
    "speech_settings": "System speech settings",
    "assets": "The recognizer reported that this language is unavailable offline. Its inventory may be incomplete; check system dictation settings or choose the language manually.",
    "permission": "Microphone permission was denied. Enable it in app settings to dictate. You can still type your note.",
    "unsupported_locale": "The on-device recognizer does not support this language. You can still type your note.",
    "no_speech": "No speech was recognized. Check the microphone and try again, or type your note.",
    "recognizer_busy": "The microphone or recognizer is busy. Stop other recording apps and try again.",
    "audio_error": "The microphone could not start. Check microphone access and try again.",
    "listen": "Listen offline",
    "voice": "Installed offline voice",
    "voice_model": "Reading voice / model",
    "audio_buffer": "Audio buffer",
    "audio_settings_unavailable":
        "Audio settings are still loading. Close this message and try again.",
    "language": "Speech language",
    "play": "Play",
    "pause": "Pause",
    "resume": "Resume",
    "stop": "Stop",
    "previous": "Previous sentence",
    "next": "Next sentence",
    "follow": "Follow passage",
    "speed": "Speed",
    "sleep": "Sleep timer",
    "off": "Off",
    "minutes": "minutes",
    "close": "Close player",
    "preparing_voice": "Preparing the voice… Playback will start shortly.",
    "loading": "Checking installed voices…",
    "unavailable":
        "The speech engine did not expose an offline voice for this language.",
    "empty": "No readable extracted text. Original files are preserved.",
    "retry": "Try again",
    "dictate": "Dictate note",
    "privacy": "Recognition stays on this device. Recordings are not saved. Only text you confirm enters the editor; save your note separately.",
    "start": "Start dictation",
    "finish": "Finish dictation",
    "insert": "Insert text",
    "discard": "Discard",
    "typed": "On-device recognition is unavailable for this language or microphone access was denied. You can still type your note.",
    "transcript": "Review and edit transcript",
    "recording": "Listening…",
    "preparing": "Preparing microphone… Wait before speaking.",
    "finalizing": "Finishing…",
    "failed":
        "Speech stopped or is unavailable. You can keep editing your text.",
    "position": "Listening position could not be saved.",
    "manual_language": "Choose another language",
    "manual_language_hint": "Use a language even if the system inventory omits it. This choice does not confirm that an offline voice or dictation model is installed.",
    "language_tag": "Language code",
    "speech_diagnostics": "Check detected voices",
    "diagnostics_unavailable": "Voice details are unavailable on this device.",
  };
}

const speechLocales = {
  'en-US': 'English (US)',
  'en-GB': 'English (UK)',
  'es-ES': 'Español',
  'it-IT': 'Italiano',
  'ca-ES': 'Català',
};
String defaultSpeechLocale() {
  final language = PlatformDispatcher.instance.locale.languageCode;
  return language == 'it'
      ? 'it-IT'
      : language == 'es'
      ? 'es-ES'
      : 'en-US';
}

String speechErrorKey(String? code) =>
    const {
      'auto_dictation_unavailable',
      'assets',
      'local_recognizer_missing',
      'permission',
      'unsupported_locale',
      'no_speech',
      'recognizer_busy',
      'audio_error',
    }.contains(code)
    ? code!
    : 'typed';

/// Only known, content-free playback reasons reach the UI.
String playbackErrorKey(String? code) =>
    const {
      'playback_voice_rejected',
      'playback_assets',
      'playback_output',
      'playback_audio_focus',
      'playback_synthesis',
      'playback_service',
    }.contains(code)
    ? code!
    : 'playback_failed';
