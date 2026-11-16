import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'native_speech.dart';
import 'voice_pack_catalog.dart';
import 'voice_pack_store.dart';
import 'voice_synthesizer.dart';

/// Number of generated chunks kept ahead of the currently playing chunk.
/// Native file bridges mirror this value so pause/resume can keep preparing
/// audio without accepting unbounded cache growth.
const localAudioBufferAhead = 6;

typedef OpenVoiceSynthesizer = Future<VoiceSynthesizer> Function(
  String,
  String,
);
typedef OpenSupertonicSynthesizer = Future<VoiceSynthesizer> Function(
  String,
  String,
);

/// Combines OS speech/dictation with explicitly installed, entirely local voices.
/// Native media services own WAV playback; a bounded worker prepares lookahead.
class DownloadedSpeech implements SpeechTransport {
  DownloadedSpeech(
    this.native,
    this.packs, {
    this.openSynthesizer = PiperSynthesizer.open,
    this.openSupertonicSynthesizer = PiperSynthesizer.openSupertonic,
    Future<Directory> Function()? temporaryDirectory,
  }) : _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory;
  final SpeechTransport native;
  final VoicePackStore packs;
  final OpenVoiceSynthesizer openSynthesizer;
  final OpenSupertonicSynthesizer openSupertonicSynthesizer;
  final Future<Directory> Function() _temporaryDirectory;
  Future<Directory>? _temporaryRoot;
  late final _events = StreamController<Map<String, dynamic>>.broadcast(
    onListen: _subscribe,
  );
  StreamSubscription<Map<String, dynamic>>? _subscription;
  _LocalSession? _session;
  Future<void> _transition = Future.value();
  Future<void> _drain = Future.value();
  int _epoch = 0;
  String? _requestedSession;
  String? _failedSession;
  @override
  Stream<Map<String, dynamic>> get events => _events.stream;
  void _subscribe() {
    _subscription ??= native.events.listen((event) {
      final session = _session;
      if (session != null && event['session'] == session.id) {
        final index = event['index'];
        switch (event['type']) {
          case 'playing':
          case 'audioRequest':
          case 'paused':
            if (index is int && index >= 0 && index < session.chunks.length) {
              session.index = index;
              session.paused = event['type'] == 'paused';
              _pump(session);
            }
          case 'completed':
          case 'stopped':
          case 'error':
            unawaited(_release(session));
        }
      }
      if (event['type'] == 'stopped' && event['session'] == _failedSession) {
        _failedSession = null;
      } else {
        _events.add(
          event['type'] == 'audioRequest'
              ? {...event, 'type': 'preparing'}
              : event,
        );
      }
    }, onError: _events.addError);
  }

  void _publishBuffer(_LocalSession session) {
    if (session.cancelled) return;
    var through = session.index - 1;
    while (session.files.containsKey(through + 1)) {
      through++;
    }
    _events.add({
      'type': 'buffer',
      'session': session.id,
      'index': session.index,
      'bufferedThrough': through,
      'bufferedTotal': session.chunks.length,
    });
  }

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]) async {
    final args = arguments ?? <String, dynamic>{};
    if (method == 'voices') {
      List<dynamic> system = [];
      try {
        system = (await native.call(method, args)) as List;
      } catch (_) {
        /* Local packs work even when the OS has no TTS engine. */
      }
      try {
        await packs.load();
      } catch (_) {
        return system;
      }
      final locale = args['locale'] as String?;
      return [
        for (final pack in packs.catalog)
          if (!pack.isSupertonic &&
              packs.installed.containsKey(pack.id) &&
              (locale == null ||
                  locale.split('-').first == pack.locale.split('-').first))
            {
              'id': pack.voiceId,
              'name': '${pack.name} · Piper',
              'locale': pack.locale,
            },
        for (final pack in packs.catalog)
          if (pack.isSupertonic && packs.installed.containsKey(pack.id))
            for (final style in supertonicVoices)
              for (final language in supertonicLocales)
                if (locale == null ||
                    locale.split('-').first == language.split('-').first)
                  {
                    'id': 'local-supertonic:${style.id}',
                    'name': '${style.name} · Supertonic',
                    'locale': language,
                  },
        ...system,
      ];
    }
    if (method == 'listen') {
      final ticket = ++_epoch;
      _requestedSession = args['session'] as String;
      final voice = args['voice'];
      final pack = packs.catalog.where((p) => p.voiceId == voice).firstOrNull;
      final style = supertonicVoices
          .where((s) => voice == 'local-supertonic:${s.id}')
          .firstOrNull;
      final supertonicPack = style == null
          ? null
          : packs.catalog.where((p) => p.isSupertonic).firstOrNull;
      // Serialize model lifetimes, including rapid voice/seek changes.
      final result = _transition.then(
        (_) => _start(args, pack ?? supertonicPack, style, ticket),
      );
      _transition = result.catchError((Object _) {});
      return result;
    }
    if (method == 'stopAll' || method == 'speechSettings') {
      _epoch++;
      _requestedSession = null;
      final result = await native.call(method, args);
      final session = _session;
      if (session != null) await _release(session);
      await _transition;
      await _drain;
      return result;
    } else if (method == 'stop') {
      if (_requestedSession == args['session']) {
        _epoch++;
        _requestedSession = null;
      }
      final result = await native.call(method, args);
      if (_session?.id == args['session']) await _release(_session!);
      return result;
    }
    return native.call(method, args);
  }

  Future<void> _start(
    Map<String, dynamic> args,
    VoicePack? pack,
    VoiceReference? style,
    int ticket,
  ) async {
    if (ticket != _epoch) return;
    await _drain;
    if (ticket != _epoch) return;
    final previous = _session;
    if (previous != null) {
      await native.call('stop', {'session': previous.id});
      await _release(previous);
    }
    if (ticket != _epoch) return;
    if (pack == null) {
      if ((args['voice'] as String).startsWith('local-')) {
        throw PlatformException(code: 'playback_assets');
      }
      await native.call('listen', args);
      return;
    }
    await packs.load();
    if (ticket != _epoch) return;
    final directory = packs.installed[pack.id];
    final locale = args['locale'] as String;
    final localeSupported = pack.isSupertonic
        ? supertonicLocales.any(
            (v) => v.split('-').first == locale.split('-').first,
          )
        : locale == pack.locale;
    if (directory == null || packs.active == pack.id || !localeSupported) {
      throw PlatformException(code: 'playback_assets');
    }
    final chunks = (args['chunks'] as List).cast<String>();
    if (chunks.isEmpty || chunks.any((s) => s.isEmpty || s.length > 450)) {
      throw PlatformException(code: 'playback_failed');
    }
    await native.call('stopAll');
    if (ticket != _epoch) return;
    final session = _LocalSession(
      args['session'] as String,
      chunks,
      (args['index'] as int).clamp(0, chunks.length - 1),
      (args['rate'] as num).toDouble().clamp(.75, 2),
    );
    _session = session;
    session.pumping = true;
    try {
      session.work = () async {
        // Enter the native media session during the explicit user action, before
        // model loading, so screen-off preparation has bounded service ownership.
        await native.call('listenFiles', {
          'session': session.id,
          'count': chunks.length,
          'index': session.index,
          'voice': args['voice'],
          'rate': session.rate,
          'sleepMinutes': args['sleepMinutes'],
        });
        if (session.cancelled) return;
        session.directory =
            await (await (_temporaryRoot ??= _cleanTemporaryRoot())).createTemp(
              'reading-voice-',
            );
        if (session.cancelled) return;
        session.synthesizer = pack.isSupertonic
            ? await openSupertonicSynthesizer(
                directory,
                locale.split('-').first,
              )
            : await openSynthesizer(directory, pack.model);
        session.style = style;
        session.language = locale.split('-').first;
        if (session.cancelled) return;
        final first = session.index;
        await _generate(session, first);
        if (session.cancelled) return;
        await native.call('audioFile', {
          'session': session.id,
          'index': first,
          'path': session.files[first],
        });
        _publishBuffer(session);
      }();
      await session.work;
      session.pumping = false;
      _pump(session);
    } catch (_) {
      if (!session.cancelled) {
        // Native cleanup emits Stopped synchronously on some devices. Preserve
        // the synthesis failure rather than turning the reader silently idle.
        _failedSession = session.id;
        _events.add({
          'type': 'error',
          'session': session.id,
          'index': session.index,
          'reason': 'playback_synthesis',
        });
      }
      try {
        await native.call('stop', {'session': session.id});
      } catch (_) {
        /* Still release the local worker and temporary files. */
      }
      await _release(session);
      throw PlatformException(code: 'playback_synthesis');
    }
  }

  void _pump(_LocalSession session) {
    if (session.cancelled || session.pumping || session.synthesizer == null) {
      return;
    }
    session.pumping = true;
    session.work = () async {
      try {
        while (!session.cancelled) {
          final current = session.index;
          final end = current + localAudioBufferAhead;
          final needed = [
            for (var i = current; i <= end && i < session.chunks.length; i++)
              if (!session.files.containsKey(i)) i,
          ];
          if (needed.isEmpty) break;
          final next = needed.first;
          await _generate(session, next);
          if (session.cancelled) break;
          // A lock-screen seek can change the desired window during synthesis.
          if (next >= session.index &&
              next <= session.index + localAudioBufferAhead) {
            await native.call('audioFile', {
              'session': session.id,
              'index': next,
              'path': session.files[next],
            });
          }
          _publishBuffer(session);
          await _prune(session);
        }
      } catch (_) {
        if (!session.cancelled) {
          _failedSession = session.id;
          _events.add({
            'type': 'error',
            'session': session.id,
            'index': session.index,
            'reason': 'playback_synthesis',
          });
          try {
            await native.call('stop', {'session': session.id});
          } catch (_) {
            /* Release even if the native service detached. */
          }
          // Release after this work future completes, never await ourselves.
          scheduleMicrotask(() => unawaited(_release(session)));
        }
      } finally {
        session.pumping = false;
      }
    }();
  }

  Future<void> _generate(_LocalSession session, int index) async {
    final filename = p.join(session.directory!.path, '$index.wav');
    await session.synthesizer!.generateWithOptions(
      session.chunks[index],
      filename,
      session.rate,
      speakerId: session.style?.speakerId ?? 0,
      language: session.style == null ? null : session.language,
    );
    session.files[index] = filename;
  }

  Future<Directory> _cleanTemporaryRoot() async {
    final root = await _temporaryDirectory();
    // A killed process cannot run session cleanup. Only our own replaceable WAV
    // directories are removed when the first new inference session starts.
    await for (final entry in root.list(followLinks: false)) {
      if (p.basename(entry.path).startsWith('reading-voice-')) {
        try {
          await entry.delete(recursive: true);
        } on FileSystemException {
          /* The OS can evict temporary audio at any time. */
        }
      }
    }
    return root;
  }

  Future<void> _prune(_LocalSession session) async {
    for (final index in session.files.keys.toList()) {
      if (index < session.index || index > session.index + localAudioBufferAhead) {
        final path = session.files.remove(index)!;
        final file = File(path);
        try {
          if (await file.exists()) await file.delete();
        } on FileSystemException {
          /* A concurrently evicted cache is already gone. */
        }
      }
    }
  }

  Future<void> _release(_LocalSession session) {
    if (session.closing != null) return session.closing!;
    session.cancelled = true;
    if (identical(_session, session)) _session = null;
    final closing = session.closing = () async {
      try {
        await session.work;
      } catch (_) {
        /* Release failed initialization too. */
      }
      try {
        await session.synthesizer?.close();
      } finally {
        final directory = session.directory;
        if (directory != null && await directory.exists()) {
          try {
            await directory.delete(recursive: true);
          } on FileSystemException {
            /* Retry stale cache cleanup at the next start. */
          }
        }
      }
    }();
    _drain = closing.catchError((Object _) {});
    return closing;
  }
}

class _LocalSession {
  final String id;
  final List<String> chunks;
  final double rate;
  int index;
  bool cancelled = false, pumping = false, paused = false;
  Directory? directory;
  VoiceSynthesizer? synthesizer;
  VoiceReference? style;
  String? language;
  final files = <int, String>{};
  Future<void> work = Future.value();
  Future<void>? closing;
  _LocalSession(this.id, this.chunks, this.index, this.rate);
}
