import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'native_speech.dart';
import 'speech_text.dart';
import 'speech_copy.dart';

enum ListeningState { idle, preparing, playing, paused, completed, failed }

class AudioCoordinator extends ChangeNotifier {
  final SpeechTransport transport;
  final List<SpeechChunk> chunks;
  final Future<void> Function(int index) savePosition;
  late final StreamSubscription<Map<String, dynamic>> _subscription;
  ListeningState state = ListeningState.idle;
  String? error;
  String? activeVoiceId;
  int index = 0;
  int bufferedThrough = -1, bufferedTotal = 0;
  String? _session;
  bool _disposed = false;
  double get bufferFraction {
    if (bufferedTotal <= 0) return 0;
    return ((bufferedThrough + 1) / bufferedTotal).clamp(0.0, 1.0);
  }
  Future<void> _writes = Future.value();
  AudioCoordinator({
    required this.transport,
    required this.chunks,
    required this.savePosition,
  }) {
    if (transport is NativeSpeech) NativeSpeech.registerStopper(stop);
    _subscription = transport.events.listen(_event, onError: (_) => _fail());
  }
  void _fail([String? reason]) {
    if (_disposed) return;
    state = ListeningState.failed;
    error = playbackErrorKey(reason);
    notifyListeners();
  }

  void _event(Map<String, dynamic> event) {
    if (_disposed || event['session'] != _session || _session == null) return;
    final position = event['index'];
    if (position is int && position >= 0 && position < chunks.length) {
      index = position;
    }
    if (event['type'] == 'buffer') {
      if (event['bufferedThrough'] is int) {
        bufferedThrough = event['bufferedThrough'] as int;
      }
      if (event['bufferedTotal'] is int) {
        bufferedTotal = event['bufferedTotal'] as int;
      }
      notifyListeners();
      return;
    }
    switch (event['type']) {
      case 'preparing':
        state = ListeningState.preparing;
      case 'playing':
        activeVoiceId = event['voice'] is String
            ? event['voice'] as String
            : activeVoiceId;
        state = ListeningState.playing;
        _save();
      case 'paused':
        state = ListeningState.paused;
        _save();
      case 'completed':
        state = ListeningState.completed;
        _save();
      case 'stopped':
        state = ListeningState.idle;
        _session = null;
        _save();
      case 'error':
        _session = null;
        _fail(event['reason'] is String ? event['reason'] as String : null);
        return;
      default:
        return;
    }
    notifyListeners();
  }

  void _save() {
    final position = index;
    _writes = _writes.then((_) => savePosition(position)).catchError((
      Object _,
    ) {
      if (!_disposed) {
        error = 'position_unsaved';
        notifyListeners();
      }
    });
  }

  Future<void> start({
    required SpeechVoice voice,
    required double rate,
    int? from,
    int sleepMinutes = 0,
  }) async {
    if (_disposed || chunks.isEmpty) return;
    final session = 'speech-${const Uuid().v4()}';
    _session = session;
    index = (from ?? index).clamp(0, chunks.length - 1);
    bufferedThrough = index - 1;
    bufferedTotal = chunks.length;
    state = ListeningState.preparing;
    error = null;
    activeVoiceId = voice.id;
    notifyListeners();
    try {
      await transport
          .call('listen', {
            'session': session,
            'chunks': chunks.map((c) => c.text).toList(),
            'index': index,
            'voice': voice.id,
            'locale': voice.locale,
            'rate': rate.clamp(.75, 2.0),
            'sleepMinutes': sleepMinutes,
          })
          // Local voices load a model and synthesize the first WAV before
          // acknowledging. Cold inference on a phone can exceed OS TTS startup.
          .timeout(Duration(seconds: voice.id.startsWith('local-') ? 120 : 15));
    } catch (failure) {
      if (_session == session) {
        // Invalidate before cleanup: native Stop must not erase the failure or
        // allow a late Playing callback to restart this timed-out request.
        _session = null;
        _fail(failure is PlatformException ? failure.code : null);
      }
      try {
        await transport.call('stop', {'session': session});
      } catch (_) {
        /* Already stopped. */
      }
    }
  }

  Future<void> command(String command) async {
    if (_session == null) return;
    try {
      await transport.call(command, {'session': _session});
    } catch (_) {
      _fail();
    }
  }

  Future<void> stop() async {
    final session = _session;
    _session = null;
    state = ListeningState.idle;
    if (!_disposed) notifyListeners();
    if (session != null) {
      try {
        await transport.call('stop', {'session': session});
      } catch (_) {
        /* Already unavailable. */
      }
    }
    await _writes;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(
      stop().whenComplete(() {
        if (transport is NativeSpeech) NativeSpeech.unregisterStopper(stop);
      }),
    );
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
