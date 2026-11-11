import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dictation_language.dart';
import 'dictation_language_setting.dart';

import 'native_speech.dart';
import 'speech_copy.dart';
import 'speech_language.dart';

Future<String?> dictateNote(
  BuildContext context, {
  SpeechTransport? transport,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      DictationDialog(transport: transport ?? NativeSpeech.instance),
);

class DictationDialog extends StatefulWidget {
  final SpeechTransport transport;
  final DictationLanguage? preferences;
  final bool speechOnly;
  final bool inlineCapture, reviewOnly;
  final String initialText;
  final ValueChanged<String?>? onCaptured;
  final Future<void> Function(String)? onSave;
  const DictationDialog({
    super.key,
    required this.transport,
    this.preferences,
    this.speechOnly = false,
    this.inlineCapture = false,
    this.reviewOnly = false,
    this.initialText = '',
    this.onCaptured,
    this.onSave,
  });
  @override
  State<DictationDialog> createState() => _DictationDialogState();
}

class _DictationDialogState extends State<DictationDialog>
    with WidgetsBindingObserver {
  final transcript = TextEditingController();
  final copy = SpeechCopy();
  late final StreamSubscription<Map<String, dynamic>> subscription;
  DictationLanguage get preferences => widget.preferences ?? dictationLanguage;
  bool loadingLanguage = true;
  String? session, error, deviceStatus;
  bool recording = false, busy = false, saving = false;
  bool permissionPending = false;
  bool preparing = false;
  Timer? deadline;
  static int serial = 0;
  @override
  void initState() {
    super.initState();
    transcript.text = widget.initialText;
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      preferences
          .load()
          .catchError((Object _) {
            /* Keep usable default if local preferences cannot be read. */
          })
          .whenComplete(() {
            if (mounted) {
              setState(() {
                loadingLanguage = false;
              });
              if (widget.inlineCapture) unawaited(start());
            }
          }),
    );
    subscription = widget.transport.events.listen(
      (e) {
        if (!mounted || session == null || e['session'] != session) return;
        if (e['type'] == 'dictationPermission') {
          permissionPending = e['active'] == true;
        } else if (e['type'] == 'dictationReady') {
          if (preparing) microphoneReady();
        } else if (e['type'] == 'transcript') {
          final value = e['text'];
          if (value is String && value.isNotEmpty) transcript.text = value;
          if (e['final'] == true) {
            permissionPending = false;
            deadline?.cancel();
            session = null;
            setState(() {
              recording = false;
              busy = false;
              preparing = false;
            });
            captureComplete();
          }
        } else if (e['type'] == 'dictationError') {
          permissionPending = false;
          deadline?.cancel();
          session = null;
          setState(() {
            recording = false;
            busy = false;
            preparing = false;
            error = copy.text(speechErrorKey(e['code'] as String?));
          });
          if (transcript.text.trim().isNotEmpty) captureComplete();
          unawaited(loadDeviceStatus());
        }
      },
      onError: (_) {
        unawaited(cancel());
        if (mounted) {
          setState(() {
            recording = false;
            busy = false;
            error = copy.text('typed');
          });
        }
      },
    );
  }

  Future<void> loadDeviceStatus() async {
    if (!widget.inlineCapture || deviceStatus != null) return;
    try {
      final status = await widget.transport.call('speechStatus');
      if (mounted &&
          status is Map &&
          status['device'] is String &&
          status['os'] is String) {
        setState(() {
          deviceStatus = '${status['device']} · ${status['os']}';
        });
      }
    } catch (_) {
      /* Optional Android-only, content-free local diagnostics. */
    }
  }

  bool completed = false;
  void captureComplete({bool discard = false}) {
    if (!widget.inlineCapture || completed) return;
    completed = true;
    widget.onCaptured?.call(discard ? null : transcript.text.trim());
  }

  Future<void> start() async {
    final token = 'dictation-${++serial}';
    session = token;
    permissionPending = false;
    setState(() {
      busy = true;
      preparing = true;
      error = null;
    });
    final locale = preferences.value;
    var captureRequested = false;
    try {
      // Pauses listening globally; it is never resumed without user action.
      await widget.transport.call('pause');
      final available = await widget.transport
          .call('dictationAvailable', {'locale': locale})
          .timeout(const Duration(seconds: 45));
      if (!mounted || session != token) return;
      if (available != true) {
        throw PlatformException(code: 'local_recognizer_missing');
      }
      transcript.clear();
      captureRequested = true;
      final started = await widget.transport
          .call('dictate', {'session': token, 'locale': locale})
          .timeout(const Duration(seconds: 45));
      if (!mounted || session != token) return;
      permissionPending = false;
      if (started is! Map || started['awaitsReady'] != true) {
        // Legacy adapters retain synchronous readiness semantics. Current
        // Android/iOS adapters wait for their session-tagged capture event.
        if (preparing) microphoneReady();
      } else if (preparing) {
        deadline = Timer(const Duration(seconds: 45), () async {
          await cancel();
          if (mounted) {
            setState(() {
              busy = false;
              error = copy.text('audio_error');
            });
          }
        });
      }
    } catch (failure) {
      if (captureRequested) {
        try {
          await widget.transport.call('cancelDictation', {'session': token});
        } catch (_) {
          /* Already stopped. */
        }
      }
      if (mounted && session == token) {
        permissionPending = false;
        setState(() {
          session = null;
          busy = false;
          preparing = false;
          error = copy.text(
            speechErrorKey(failure is PlatformException ? failure.code : null),
          );
        });
        unawaited(loadDeviceStatus());
      }
    }
  }

  void microphoneReady() {
    deadline?.cancel();
    setState(() {
      preparing = false;
      recording = true;
      busy = false;
    });
    // A tactile cue makes actual readiness noticeable without playing a sound
    // into the microphone. Unsupported feedback must never interrupt capture.
    unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    // Bounded capture even if an OEM never delivers its final callback.
    deadline = Timer(const Duration(minutes: 2), finish);
  }

  Future<void> save() async {
    if (saving || recording || busy || transcript.text.trim().isEmpty) return;
    final saveNote = widget.onSave;
    if (saveNote == null) return;
    final accepted = transcript.text.trim();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await saveNote(accepted);
      if (mounted) Navigator.pop(context, accepted);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = copy.text('voice_note_failed');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          saving = false;
        });
      }
    }
  }

  Future<void> finish() async {
    final token = session;
    if (token == null) return;
    deadline?.cancel();
    setState(() {
      recording = false;
      busy = true;
    });
    try {
      await widget.transport.call('finishDictation', {'session': token});
    } catch (_) {
      /* Keep available text. */
    }
    if (!mounted || session != token) return;
    deadline = Timer(const Duration(seconds: 3), () async {
      await cancel();
      if (mounted) {
        setState(() {
          busy = false;
        });
        if (transcript.text.trim().isNotEmpty) {
          captureComplete();
        } else {
          setState(() {
            error = copy.text('no_speech');
          });
        }
      }
    });
  }

  Future<void> cancel() async {
    final token = session;
    session = null;
    permissionPending = false;
    preparing = false;
    deadline?.cancel();
    if (token != null) {
      try {
        await widget.transport.call('cancelDictation', {'session': token});
      } catch (_) {
        /* No active microphone. */
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android can show a separate system permission activity before capture.
    // Native code independently refuses to start capture while backgrounded.
    if (permissionPending) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(cancel());
      if (mounted) {
        setState(() {
          recording = false;
          busy = false;
        });
        if (transcript.text.trim().isNotEmpty) captureComplete();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(cancel());
    unawaited(subscription.cancel());
    transcript.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    if (widget.inlineCapture) {
      return SafeArea(
        child: Material(
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${speechLanguageLabel(preferences.value)} · ${copy.text('global_language_hint')}',
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error ??
                        copy.text(
                          preparing || loadingLanguage
                              ? 'preparing'
                              : recording
                              ? 'recording'
                              : 'finalizing',
                        ),
                  ),
                ),
                if (error != null && deviceStatus != null) Text(deviceStatus!),
                if (error != null) systemSettings(),
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed: () async {
                        await cancel();
                        captureComplete(discard: true);
                      },
                      child: Text(copy.text('discard')),
                    ),
                    FilledButton(
                      onPressed: busy || loadingLanguage
                          ? null
                          : recording
                          ? finish
                          : start,
                      child: Text(copy.text(recording ? 'finish' : 'retry')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: !recording && !busy && !saving,
      child: AlertDialog(
        title: Text(copy.text(widget.speechOnly ? 'speak_note' : 'dictate')),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  copy.text(
                    widget.speechOnly ? 'speech_only_privacy' : 'privacy',
                  ),
                ),
                if (widget.speechOnly)
                  ValueListenableBuilder<String>(
                    valueListenable: preferences,
                    builder: (_, locale, _) => Text(
                      '${speechLanguageLabel(locale)} · ${copy.text('global_language_hint')}',
                    ),
                  ),
                if (!widget.speechOnly)
                  DictationLanguageSetting(
                    preferences: preferences,
                    transport: widget.transport,
                    enabled: !recording && !busy && !loadingLanguage,
                  ),
                if (error != null) Text(error!, semanticsLabel: error),
                if (error != null && !widget.reviewOnly) systemSettings(),
                if (recording || busy)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      copy.text(
                        preparing
                            ? 'preparing'
                            : recording
                            ? 'recording'
                            : 'finalizing',
                      ),
                    ),
                  ),
                if (widget.speechOnly && !widget.reviewOnly)
                  ListenableBuilder(
                    listenable: transcript,
                    builder: (_, _) => Semantics(
                      liveRegion: recording,
                      label: copy.text('speech_only_transcript'),
                      child: Text(
                        transcript.text.isEmpty
                            ? copy.text('voice_prompt')
                            : transcript.text,
                      ),
                    ),
                  )
                else
                  TextField(
                    controller: transcript,
                    readOnly: recording || busy || saving,
                    minLines: 3,
                    maxLines: 7,
                    decoration: InputDecoration(
                      labelText: copy.text('transcript'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                if (!widget.reviewOnly)
                  FilledButton(
                    onPressed: busy || loadingLanguage || saving
                        ? null
                        : recording
                        ? finish
                        : start,
                    child: Text(copy.text(recording ? 'finish' : 'start')),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: saving
                ? null
                : () async {
                    await cancel();
                    if (context.mounted) Navigator.pop(context);
                  },
            child: Text(copy.text('discard')),
          ),
          ListenableBuilder(
            listenable: transcript,
            builder: (_, _) => TextButton(
              onPressed:
                  recording || busy || saving || transcript.text.trim().isEmpty
                  ? null
                  : widget.speechOnly
                  ? save
                  : () => Navigator.pop(context, transcript.text.trim()),
              child: Text(
                copy.text(
                  widget.speechOnly
                      ? (saving
                            ? 'saving'
                            : widget.reviewOnly
                            ? 'accept'
                            : 'save_note')
                      : 'insert',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget systemSettings() => TextButton.icon(
    icon: const Icon(Icons.settings_voice),
    label: Text(copy.text('dictation_settings')),
    onPressed: () async {
      await cancel();
      try {
        await widget.transport.call('speechSettings', {'kind': 'dictation'});
      } catch (_) {
        /* The existing error and editable text remain available. */
      }
    },
  );
}
