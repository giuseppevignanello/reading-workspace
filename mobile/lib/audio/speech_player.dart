import '../l10n/app_localizations.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../widgets/reader_text.dart';
import 'audio_coordinator.dart';
import 'dictation_language.dart';
import 'dictation_language_setting.dart';
import 'native_speech.dart';
import 'speech_copy.dart';
import 'speech_text.dart';
import 'speech_language.dart';
import 'voice_pack_manager.dart';

class SpeechPlayer extends StatefulWidget {
  final WorkspaceRepository repo;
  final SpeechTransport? transport;
  final DictationLanguage? preferences;
  final Map<String, dynamic> document;
  final List<Map<String, dynamic>> passages;
  final ReaderText Function(Map<String, dynamic>) display;
  final String? startPassage;
  final int? startOffset;
  final String? Function()? currentPassage;
  final VoidCallback onClose;
  final void Function(SpeechChunk) onFollow;
  final void Function(SpeechChunk?) onSpoken;
  const SpeechPlayer({
    super.key,
    required this.repo,
    this.transport,
    this.preferences,
    required this.document,
    required this.passages,
    required this.display,
    required this.onClose,
    required this.onFollow,
    required this.onSpoken,
    this.startPassage,
    this.startOffset,
    this.currentPassage,
  });
  @override
  State<SpeechPlayer> createState() => SpeechPlayerState();
}

class SpeechPlayerState extends State<SpeechPlayer>
    with WidgetsBindingObserver {
  AudioCoordinator? audio;
  final copy = SpeechCopy();
  DictationLanguage get preferences => widget.preferences ?? dictationLanguage;
  String locale = '', positionKey = '';
  String? languageError;
  List<SpeechVoice> installedVoices = [];
  List<SpeechVoice> voices = [];
  SpeechVoice? voice;
  double rate = 1;
  int sleep = 0, probe = 0;
  bool loading = true, follow = true;
  bool speechSettingsOpen = false;
  final preferredVoices = <String, String>{};
  Future<void> preferenceWrites = Future.value();
  StateSetter? settingsRefresh;
  void update(VoidCallback change) {
    if (!mounted) return;
    setState(change);
    settingsRefresh?.call(() {});
  }

  Future<void> openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          settingsRefresh = refresh;
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .85,
            ),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: settings(context),
                ),
              ),
            ),
          );
        },
      ),
    );
    settingsRefresh = null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    preferences.addListener(languageChanged);
    unawaited(
      load().catchError((Object _) {
        if (mounted) {
          update(() {
            loading = false;
          });
        }
      }),
    );
  }

  Future<void> load() async {
    await preferences.load();
    try {
      final settings = jsonDecode(
        await widget.repo.store.meta('audio_preferences') ?? 'null',
      );
      if (settings is Map) {
        final oldLocale = settings['locale'];
        if (!preferences.hasSavedChoice &&
            oldLocale is String &&
            DictationLanguage.valid(oldLocale)) {
          // Preserve an existing explicit listening choice on the first upgrade.
          await preferences.choose(oldLocale);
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
      chunks.addAll(
        speechChunks(p['id'] as String, widget.display(p), maxChars: 400),
      );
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
    update(() {});
    final a = audio!;
    final actual = voices.where((v) => v.id == a.activeVoiceId).firstOrNull;
    if (actual != null) voice = actual;
    widget.onSpoken(
      (a.state == ListeningState.playing || a.state == ListeningState.paused) &&
              a.chunks.isNotEmpty
          ? a.chunks[a.index]
          : null,
    );
    if (follow && a.state == ListeningState.playing && a.chunks.isNotEmpty) {
      widget.onFollow(a.chunks[a.index]);
    }
  }

  Future<void> loadVoices() async {
    if (!mounted) return;
    final generation = ++probe;
    update(() {
      loading = true;
      voice = null;
      voices = [];
      languageError = null;
    });
    try {
      final response = await (widget.transport ?? NativeSpeech.instance)
          .call('voices')
          .timeout(const Duration(seconds: 10));
      if (!mounted || probe != generation) return;
      installedVoices = (response as List)
          .map((v) => SpeechVoice.fromMap(v as Map))
          .toList();
      locale = preferences.value;
      if (locale == 'auto') {
        // Sample the current part of the source, bounded and never persisted.
        final sample = audio!.chunks
            .skip(audio!.index)
            .take(30)
            .map((c) => c.text)
            .join(' ');
        final detected = await (widget.transport ?? NativeSpeech.instance)
            .call('detectLanguage', {
              'text': String.fromCharCodes(sample.runes.take(4000)),
            })
            .timeout(const Duration(seconds: 5));
        if (!mounted || probe != generation) return;
        if (detected is! String ||
            !DictationLanguage.valid(detected) ||
            detected == 'auto') {
          languageError = 'auto_unavailable';
          locale = '';
        } else {
          locale = detected;
        }
      }
      voices = voicesForLanguage(installedVoices, locale);
      if (voices.isNotEmpty) {
        final preferred = voices
            .where((v) => v.id == preferredVoices[locale])
            .firstOrNull;
        voice = preferred ?? voices.first;
      }
    } catch (_) {
      /* Offline-only unavailable state, never a network fallback. */
      if (preferences.value == 'auto' && installedVoices.isNotEmpty) {
        languageError = 'auto_unavailable';
      }
    }
    if (mounted && probe == generation) {
      update(() {
        loading = false;
      });
    }
  }

  void savePreferences() {
    if (!mounted) return;
    if (voice != null) preferredVoices[locale] = voice!.id;
    final payload = jsonEncode({
      'version': 3,
      'rate': rate,
      'voices': preferredVoices,
    });
    preferenceWrites = preferenceWrites
        .then((_) => widget.repo.store.setMeta('audio_preferences', payload))
        .catchError((Object _) {
          if (mounted) {
            update(() {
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

  void languageChanged() {
    if (audio == null) return;
    unawaited(() async {
      await audio?.stop();
      await loadVoices();
    }());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    preferences.removeListener(languageChanged);
    audio?.removeListener(changed);
    audio?.dispose();
    super.dispose();
  }

  Future<void> play([int? index]) async {
    final a = audio;
    if (voice != null && a != null) {
      await a.start(
        voice: voice!,
        rate: rate,
        from: index,
        sleepMinutes: sleep,
      );
    }
  }

  List<Widget> settings(BuildContext context) {
    final a = audio;
    final playing =
        a?.state == ListeningState.playing ||
        a?.state == ListeningState.preparing;
    return [
      Text(
        tr(context, "Audio settings"),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      DropdownButtonFormField<int>(
        initialValue: sleep,
        isExpanded: true,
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
          update(() => sleep = v!);
          if (playing) await play();
        },
      ),
      if (a != null && a.chunks.isNotEmpty) ...[
        DropdownButtonFormField<String>(
          key: ValueKey('section:${a.chunks[a.index].passageId}'),
          initialValue: a.chunks[a.index].passageId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: tr(context, "Start from section"),
          ),
          items: [
            for (final p in widget.passages.where(
              (p) => a.chunks.any((c) => c.passageId == p['id']),
            ))
              DropdownMenuItem<String>(
                value: p['id'] as String,
                child: Text(
                  '${p['page'] != null ? 'Page ${p['page']}' : 'Section ${widget.passages.indexOf(p) + 1}'} · ${widget.display(p).text}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (id) async {
            await a.stop();
            if (!mounted) return;
            update(
              () => a.index = a.chunks.indexWhere((c) => c.passageId == id),
            );
            if (preferences.value == 'auto') await loadVoices();
          },
        ),
        if (widget.currentPassage != null)
          TextButton(
            onPressed: () async {
              final target = a.chunks.indexWhere(
                (c) => c.passageId == widget.currentPassage!(),
              );
              if (target < 0) return;
              await a.stop();
              if (!mounted) return;
              update(() => a.index = target);
              if (preferences.value == 'auto') await loadVoices();
            },
            child: Text(tr(context, "Use current reading section")),
          ),
      ],
      if (loading) Text(copy.text('loading')),
      if (a != null && a.chunks.isEmpty) Text(copy.text('empty')),
      if (!loading && voices.isEmpty)
        Text(copy.text(languageError ?? 'unavailable')),
      TextButton.icon(
        icon: const Icon(Icons.download_outlined),
        label: Text(tr(context, 'Offline reading voices')),
        onPressed: () async {
          await a?.stop();
          if (!context.mounted) return;
          await showVoicePacks(context);
          if (mounted) await loadVoices();
        },
      ),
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
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(copy.text('unavailable'))));
            }
          }
        },
      ),
      if (a?.error != null)
        Text(
          copy.text(
            a!.error == 'position_unsaved'
                ? 'position'
                : playbackErrorKey(a.error),
          ),
        ),
      DictationLanguageSetting(
        preferences: preferences,
        transport: widget.transport,
        voices: installedVoices,
      ),
      Text(copy.text('audio_language_hint')),
      if (!loading && preferences.value == 'auto' && locale.isNotEmpty)
        Text(
          '${copy.text('detected_language')}: ${speechLanguageLabel(locale)}',
        ),
      if (voices.isNotEmpty)
        DropdownButtonFormField<String>(
          isExpanded: true,
          key: ValueKey('$locale:${voices.length}:${voice?.id}'),
          initialValue: voice?.id,
          decoration: InputDecoration(labelText: copy.text('voice_model')),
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
              update(() {
                voice = voices.firstWhere((v) => v.id == id);
              });
              savePreferences();
            }
          },
        ),
      SwitchListTile(
        dense: true,
        title: Text(copy.text('follow')),
        value: follow,
        onChanged: (v) {
          update(() => follow = v);
          if (v) changed();
        },
      ),
      if (a != null && a.chunks.isNotEmpty)
        Text(
          '${a.index + 1} / ${a.chunks.length}',
          semanticsLabel: '${a.index + 1} / ${a.chunks.length}',
        ),
      if (!loading && voices.isEmpty)
        TextButton(onPressed: loadVoices, child: Text(copy.text('retry'))),
    ];
  }

  Widget waitingStatus(BuildContext context, String message) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('audio-waiting-status'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.primary),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final a = audio;
    final playable =
        voice != null && a != null && a.chunks.isNotEmpty && !loading;
    final playing =
        a?.state == ListeningState.playing ||
        a?.state == ListeningState.preparing;
    final colors = Theme.of(context).colorScheme;
    return Material(
      elevation: 8,
      color: colors.surfaceContainerHigh,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading || a?.state == ListeningState.preparing)
                  waitingStatus(
                    context,
                    copy.text(loading ? 'loading' : 'preparing_voice'),
                  ),
                if (a != null &&
                    a.activeVoiceId?.startsWith('local-') == true &&
                    (a.state == ListeningState.preparing ||
                        a.state == ListeningState.playing ||
                        a.state == ListeningState.paused))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Semantics(
                      label: copy.text('audio_buffer'),
                      value:
                          '${(a.bufferFraction * 100).round()} percent buffered',
                      child: LinearProgressIndicator(value: a.bufferFraction),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: copy.text('previous'),
                      icon: const Icon(Icons.skip_previous),
                      onPressed: !playable
                          ? null
                          : () => play(
                              (a.index - 1).clamp(0, a.chunks.length - 1),
                            ),
                    ),
                    IconButton(
                      tooltip: copy.text(playing ? 'pause' : 'play'),
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      onPressed: !playable
                          ? null
                          : () {
                              if (playing) {
                                unawaited(a.command('pause'));
                                return;
                              }
                              if (a.state == ListeningState.paused) {
                                unawaited(a.command('resume'));
                                return;
                              }
                              unawaited(play());
                            },
                    ),
                    IconButton(
                      tooltip: copy.text('stop'),
                      icon: const Icon(Icons.stop),
                      onPressed: a?.stop,
                    ),
                    IconButton(
                      tooltip: tr(context, "Stop and close listening"),
                      icon: const Icon(Icons.stop_circle_outlined),
                      onPressed: () async {
                        await a?.stop();
                        if (mounted) widget.onClose();
                      },
                    ),
                    IconButton(
                      tooltip: copy.text('next'),
                      icon: const Icon(Icons.skip_next),
                      onPressed: !playable
                          ? null
                          : () => play(
                              (a.index + 1).clamp(0, a.chunks.length - 1),
                            ),
                    ),
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () async {
                          const speeds = [.75, 1.0, 1.25, 1.5, 1.75, 2.0];
                          update(
                            () => rate = speeds.firstWhere(
                              (v) => v > rate,
                              orElse: () => speeds.first,
                            ),
                          );
                          savePreferences();
                          if (playing) await play();
                        },
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${rate.toStringAsFixed(2)}×'),
                        ),
                      ),
                    ),
                  ],
                ),
                if (a != null && a.chunks.isEmpty) Text(copy.text('empty')),
                if (!loading && voices.isEmpty)
                  Text(copy.text(languageError ?? 'unavailable')),
                if (a?.error != null)
                  Text(
                    copy.text(
                      a!.error == 'position_unsaved'
                          ? 'position'
                          : playbackErrorKey(a.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
