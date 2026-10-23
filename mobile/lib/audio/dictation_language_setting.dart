import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'dictation_language.dart';
import 'native_speech.dart';
import 'speech_copy.dart';
import 'speech_language.dart';

/// One global choice, populated from installed voices/recognition assets.
class DictationLanguageSetting extends StatefulWidget {
  final DictationLanguage preferences;
  final SpeechTransport? transport;
  final List<SpeechVoice>? voices;
  final bool enabled;
  const DictationLanguageSetting({
    super.key,
    required this.preferences,
    this.transport,
    this.voices,
    this.enabled = true,
  });
  @override
  State<DictationLanguageSetting> createState() =>
      _DictationLanguageSettingState();
}

class _DictationLanguageSettingState extends State<DictationLanguageSetting>
    with WidgetsBindingObserver {
  final languages = <String, String>{};
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.voices == null &&
        widget.enabled) {
      unawaited(load());
    }
  }

  Future<void> choose(String value) async {
    try {
      await widget.preferences.choose(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(SpeechCopy().text('preferences_unsaved'))),
        );
      }
    }
  }

  Future<void> manualLanguage() async {
    final copy = SpeechCopy();
    var tag = '';
    final value = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(copy.text('manual_language')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(copy.text('manual_language_hint')),
                Wrap(
                  children: speechLocales.entries
                      .map(
                        (entry) => TextButton(
                          onPressed: () => Navigator.pop(context, entry.key),
                          child: Text(entry.value),
                        ),
                      )
                      .toList(),
                ),
                TextField(
                  onChanged: (value) => update(() {
                    tag = value.trim();
                  }),
                  decoration: InputDecoration(
                    labelText: copy.text('language_tag'),
                    hintText: 'fr-FR, de-DE, ja-JP…',
                  ),
                  autocorrect: false,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(copy.text('discard')),
            ),
            TextButton(
              onPressed: DictationLanguage.valid(tag) && tag != 'auto'
                  ? () => Navigator.pop(context, tag)
                  : null,
              child: Text(copy.text('accept')),
            ),
          ],
        ),
      ),
    );
    if (value != null && mounted) await choose(value);
  }

  Future<void> diagnostics() async {
    final copy = SpeechCopy();
    String details;
    try {
      final result = await (widget.transport ?? NativeSpeech.instance)
          .call('speechDiagnostics')
          .timeout(const Duration(seconds: 10));
      details = result is Map
          ? const JsonEncoder.withIndent('  ').convert(result)
          : copy.text('diagnostics_unavailable');
    } catch (_) {
      details = copy.text('diagnostics_unavailable');
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(copy.text('speech_diagnostics')),
        content: SingleChildScrollView(child: SelectableText(details)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(copy.text('close')),
          ),
        ],
      ),
    );
  }

  @override
  void didUpdateWidget(DictationLanguageSetting oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.voices != oldWidget.voices) unawaited(load());
  }

  Future<void> load() async {
    final ticket = ++generation;
    final transport = widget.transport ?? NativeSpeech.instance;
    final found = <String, String>{};
    try {
      final voices =
          widget.voices ??
          ((await transport.call('voices').timeout(const Duration(seconds: 7)))
                  as List)
              .map((v) => SpeechVoice.fromMap(v as Map))
              .toList();
      for (final voice in voices) {
        found[voice.locale] =
            voice.languageName ?? speechLanguageLabel(voice.locale);
      }
    } catch (_) {
      /* A missing TTS engine must not hide dictation assets. */
    }
    try {
      final locales = await transport
          .call('dictationLanguages')
          .timeout(const Duration(seconds: 3));
      if (locales is List) {
        for (final locale in locales.whereType<String>()) {
          if (DictationLanguage.valid(locale)) {
            found.putIfAbsent(locale, () => speechLanguageLabel(locale));
          }
        }
      }
    } catch (_) {
      /* Inventory is optional on older/OEM recognizers. */
    }
    if (mounted && generation == ticket) {
      setState(() {
        languages
          ..clear()
          ..addAll(found);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: widget.preferences,
    builder: (context, locale, _) {
      final choices = <String, String>{
        'auto': speechLanguageLabel('auto'),
        ...Map.fromEntries(
          languages.entries.toList()
            ..sort((a, b) => a.value.compareTo(b.value)),
        ),
        // Preserve an explicit saved choice if an engine is temporarily absent.
        if (locale != 'auto' && !languages.containsKey(locale))
          locale: speechLanguageLabel(locale),
      };
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('$locale:${choices.keys.join(',')}'),
            initialValue: locale,
            decoration: InputDecoration(
              labelText: SpeechCopy().text('audio_language'),
            ),
            items: choices.entries
                .map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: !widget.enabled
                ? null
                : (value) async {
                    if (value == null) return;
                    await choose(value);
                  },
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: widget.enabled ? manualLanguage : null,
                child: Text(SpeechCopy().text('manual_language')),
              ),
              TextButton(
                onPressed: widget.enabled ? diagnostics : null,
                child: Text(SpeechCopy().text('speech_diagnostics')),
              ),
            ],
          ),
        ],
      );
    },
  );
}
