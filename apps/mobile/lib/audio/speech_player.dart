import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../widgets/reader_text.dart';
import 'audio_coordinator.dart';
import 'native_speech.dart';
import 'speech_copy.dart';
import 'speech_text.dart';

class SpeechPlayer extends StatefulWidget {
  final WorkspaceRepository repo;
  final SpeechTransport? transport;
  final Map<String, dynamic> document;
  final List<Map<String, dynamic>> passages;
  final ReaderText Function(Map<String, dynamic>) display;
  final String? startPassage;
  final int? startOffset;
  final VoidCallback onClose;
  final void Function(String) onFollow;
  final void Function(SpeechChunk?) onSpoken;
  const SpeechPlayer({
    super.key,
    required this.repo,
    this.transport,
    required this.document,
    required this.passages,
    required this.display,
    required this.onClose,
    required this.onFollow,
    required this.onSpoken,
    this.startPassage,
    this.startOffset,
  });
  @override
  State<SpeechPlayer> createState() => _SpeechPlayerState();
}

class _SpeechPlayerState extends State<SpeechPlayer>
    with WidgetsBindingObserver {
  AudioCoordinator? audio;
  final copy = SpeechCopy();
  String locale = defaultSpeechLocale(), positionKey = '';
  List<SpeechVoice> voices = [];
  SpeechVoice? voice;
  double rate = 1;
  int sleep = 0, probe = 0;
  bool loading = true, follow = false;
  bool speechSettingsOpen = false;
  final preferredVoices = <String, String>{};
  Future<void> preferenceWrites = Future.value();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      load().catchError((Object _) {
        if (mounted) {
          setState(() {
            loading = false;
          });
        }
      }),
    );
  }

  Future<void> load() async {
    try {
      final settings = jsonDecode(
        await widget.repo.store.meta('audio_preferences') ?? 'null',
      );
      if (settings is Map) {
        if (speechLocales.containsKey(settings['locale'])) {
          locale = settings['locale'];
        }
        final speed = settings['rate'];
        if (speed is num && speed.isFinite && speed >= .75 && speed <= 2) {
          rate = speed.toDouble();
        }
        if (settings['voices'] is Map) {
          for (final entry in (settings['voices'] as Map).entries) {
            if (entry.key is String && entry.value is String) {
              preferredVoices[entry.key] = entry.value;
            }
          }
        }
      }
    } catch (_) {
      /* Use safe defaults for invalid local preferences. */
    }
    if (!mounted) return;
    final chunks = <SpeechChunk>[];
    for (final p in widget.passages) {
      chunks.addAll(speechChunks(p['id'] as String, widget.display(p)));
    }
    final uuid = await widget.repo.store.identity(
      'documents',
      widget.document['id'],
    );
    positionKey = 'audio_position:$uuid';
    if (!mounted) return;
    final coordinator = AudioCoordinator(
      transport: widget.transport ?? NativeSpeech.instance,
      chunks: chunks,
      savePosition: (index) async {
        final c = chunks[index];
        await widget.repo.store.setMeta(
          positionKey,
          jsonEncode({
            'version': 1,
            'content_hash': widget.document['content_hash'],
            'passage_id': c.passageId,
            'start': c.source.start,
          }),
        );
      },
    );
    audio = coordinator;
    coordinator.addListener(changed);
    // Explicit selection/current passage takes precedence; otherwise restore audio.
    String? passage = widget.startPassage;
    int offset = widget.startOffset ?? 0;
    if (passage == null) {
      try {
        final saved = jsonDecode(
          await widget.repo.store.meta(positionKey) ?? 'null',
        );
        if (saved is Map &&
            saved['version'] == 1 &&
            saved['content_hash'] == widget.document['content_hash']) {
          passage = saved['passage_id'] as String?;
          offset = saved['start'] as int? ?? 0;
        }
      } catch (_) {
        /* Invalid/stale metadata is ignored. */
      }
    }
    final target = chunks.indexWhere(
      (c) => c.passageId == passage && c.source.end > offset,
    );
    if (target >= 0) coordinator.index = target;
    await loadVoices();
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    final a = audio!;
    widget.onSpoken(
      (a.state == ListeningState.playing || a.state == ListeningState.paused) &&
              a.chunks.isNotEmpty
          ? a.chunks[a.index]
          : null,
    );
    if (follow && a.state == ListeningState.playing && a.chunks.isNotEmpty) {
      widget.onFollow(a.chunks[a.index].passageId);
    }
  }

  Future<void> loadVoices() async {
    if (!mounted) return;
    final generation = ++probe;
    setState(() {
      loading = true;
      voice = null;
      voices = [];
    });
    try {
      final response = await (widget.transport ?? NativeSpeech.instance)
          .call('voices', {'locale': locale})
          .timeout(const Duration(seconds: 10));
      if (!mounted || probe != generation) return;
      voices = (response as List)
          .map((v) => SpeechVoice.fromMap(v as Map))
          .toList();
      if (voices.isNotEmpty) {
        voice =
            voices.where((v) => v.id == preferredVoices[locale]).firstOrNull ??
            voices.first;
      }
    } catch (_) {
      /* Offline-only unavailable state, never a network fallback. */
    }
    if (mounted && probe == generation) {
      setState(() {
        loading = false;
      });
    }
  }

  void savePreferences() {
    if (!mounted) return;
    if (voice != null) preferredVoices[locale] = voice!.id;
    final payload = jsonEncode({
      'version': 1,
      'locale': locale,
      'rate': rate,
      'voices': preferredVoices,
    });
    preferenceWrites = preferenceWrites
        .then((_) => widget.repo.store.setMeta('audio_preferences', payload))
        .catchError((Object _) {
          if (mounted) {
            setState(() {
              audio?.error = 'position_unsaved';
            });
          }
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && speechSettingsOpen) {
      speechSettingsOpen = false;
      unawaited(loadVoices());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    audio?.removeListener(changed);
    audio?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = audio;
    final playing =
        a?.state == ListeningState.playing ||
        a?.state == ListeningState.preparing;
    Future<void> play([int? index]) async {
      if (voice != null && a != null) {
        await a.start(
          voice: voice!,
          rate: rate,
          from: index,
          sleepMinutes: sleep,
        );
      }
    }

    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .45,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(copy.text('listen'))),
                    IconButton(
                      onPressed: widget.onClose,
                      tooltip: copy.text('close'),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (loading) Text(copy.text('loading')),
                if (a != null && a.chunks.isEmpty) Text(copy.text('empty')),
                if (!loading && voices.isEmpty) Text(copy.text('unavailable')),
                TextButton.icon(
                  icon: const Icon(Icons.settings_voice),
                  label: Text(copy.text('speech_settings')),
                  onPressed: () async {
                    await a?.stop();
                    speechSettingsOpen = true;
                    try {
                      await (widget.transport ?? NativeSpeech.instance).call(
                        'speechSettings',
                      );
                    } catch (_) {
                      speechSettingsOpen = false;
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(copy.text('unavailable'))),
                        );
                      }
                    }
                  },
                ),
                if (a?.error != null)
                  Text(
                    copy.text(
                      a!.error == 'position_unsaved' ? 'position' : 'failed',
                    ),
                  ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: locale,
                  decoration: InputDecoration(labelText: copy.text('language')),
                  items: speechLocales.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) async {
                    await a?.stop();
                    if (!mounted) return;
                    locale = v!;
                    await loadVoices();
                    savePreferences();
                  },
                ),
                if (voices.isNotEmpty)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey('$locale:${voices.length}'),
                    initialValue: voice?.id,
                    decoration: InputDecoration(labelText: copy.text('voice')),
                    items: voices
                        .map(
                          (v) => DropdownMenuItem(
                            value: v.id,
                            child: Text(
                              '${v.name} · ${v.locale}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) async {
                      await a?.stop();
                      if (mounted) {
                        setState(() {
                          voice = voices.firstWhere((v) => v.id == id);
                        });
                        savePreferences();
                      }
                    },
                  ),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    IconButton(
                      tooltip: copy.text('previous'),
                      onPressed: voice == null || a == null || a.chunks.isEmpty
                          ? null
                          : () => play(
                              (a.index - 1).clamp(0, a.chunks.length - 1),
                            ),
                      icon: const Icon(Icons.skip_previous),
                    ),
                    IconButton(
                      tooltip: copy.text(playing ? 'pause' : 'play'),
                      onPressed: voice == null || a == null || a.chunks.isEmpty
                          ? null
                          : () => playing ? a.command('pause') : play(),
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                    ),
                    IconButton(
                      tooltip: copy.text('next'),
                      onPressed: voice == null || a == null || a.chunks.isEmpty
                          ? null
                          : () => play(
                              (a.index + 1).clamp(0, a.chunks.length - 1),
                            ),
                      icon: const Icon(Icons.skip_next),
                    ),
                    IconButton(
                      tooltip: copy.text('stop'),
                      onPressed: a?.stop,
                      icon: const Icon(Icons.stop),
                    ),
                    Text('${copy.text('speed')} ${rate.toStringAsFixed(2)}×'),
                    SizedBox(
                      width: 120,
                      child: Slider(
                        value: rate,
                        min: .75,
                        max: 2,
                        divisions: 5,
                        semanticFormatterCallback: (v) =>
                            '${v.toStringAsFixed(2)}×',
                        onChanged: (v) => setState(() {
                          rate = v;
                        }),
                        onChangeEnd: (_) async {
                          savePreferences();
                          if (playing) await play();
                        },
                      ),
                    ),
                    DropdownButton<int>(
                      value: sleep,
                      hint: Text(copy.text('sleep')),
                      items: [0, 15, 30, 60]
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(
                                v == 0
                                    ? '${copy.text('sleep')}: ${copy.text('off')}'
                                    : '$v ${copy.text('minutes')}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) async {
                        setState(() {
                          sleep = v!;
                        });
                        if (playing) await play();
                      },
                    ),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  title: Text(copy.text('follow')),
                  value: follow,
                  onChanged: (v) => setState(() {
                    follow = v;
                  }),
                ),
                if (a != null && a.chunks.isNotEmpty)
                  Text(
                    '${a.index + 1} / ${a.chunks.length}',
                    semanticsLabel: '${a.index + 1} / ${a.chunks.length}',
                  ),
                if (!loading && voices.isEmpty)
                  TextButton(
                    onPressed: loadVoices,
                    child: Text(copy.text('retry')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
