import 'dart:async';

import 'package:flutter/services.dart';

class SpeechVoice {
  final String id, name, locale;
  final String? languageName;
  const SpeechVoice(this.id, this.name, this.locale, [this.languageName]);
  factory SpeechVoice.fromMap(Map value) => SpeechVoice(
    value['id'] as String,
    value['name'] as String,
    value['locale'] as String,
    value['languageName'] as String?,
  );
}

abstract interface class SpeechTransport {
  Stream<Map<String, dynamic>> get events;
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]);
}

/// This bridge has no HTTP client, provider credentials, audio files or billing.
class NativeSpeech implements SpeechTransport {
  static final instance = NativeSpeech();
  static bool _used = false;
  // A new Flutter activity may attach to an already playing native service.
  // Enable stop-at-account-boundary without initializing any speech engine.
  static void enableSessionCleanup() {
    _used = true;
  }

  static final _stoppers = <Future<void> Function()>{};
  static void registerStopper(Future<void> Function() stop) =>
      _stoppers.add(stop);
  static void unregisterStopper(Future<void> Function() stop) =>
      _stoppers.remove(stop);
  static const _methods = MethodChannel('reading_workspace/local_speech');
  static const _events = EventChannel('reading_workspace/local_speech_events');
  late final Stream<Map<String, dynamic>> _stream = _events
      .receiveBroadcastStream()
      .map((event) => Map<String, dynamic>.from(event as Map))
      .asBroadcastStream();
  @override
  Stream<Map<String, dynamic>> get events => _stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]) {
    _used = true;
    return _methods.invokeMethod<dynamic>(method, arguments);
  }

  /// Safe at account/mode boundaries, including desktop tests without a bridge.
  static Future<void> stopAll() async {
    await Future.wait(_stoppers.toList().map((stop) => stop()));
    if (!_used) return;
    try {
      await instance.call('stopAll');
    } on MissingPluginException {
      /* No engine on this platform. */
    }
  }
}
