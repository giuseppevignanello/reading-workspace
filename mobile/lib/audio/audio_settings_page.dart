import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'dictation_language.dart';
import 'native_speech.dart';
import 'speech_copy.dart';
import 'speech_language.dart';
import 'voice_pack_manager.dart';

class AudioSettingsPage extends StatefulWidget {
  final WorkspaceRepository repo;
  final SpeechTransport? transport;
  const AudioSettingsPage({super.key, required this.repo, this.transport});

  @override
  State<AudioSettingsPage> createState() => _AudioSettingsPageState();
}

class _AudioSettingsPageState extends State<AudioSettingsPage> {
  final copy = SpeechCopy();
  final preferredVoices = <String, String>{};
  List<SpeechVoice> installed = [], voices = [];
  String locale = defaultSpeechLocale();
  String? selectedVoice;
  bool loading = true;

  SpeechTransport get transport => widget.transport ?? NativeSpeech.instance;

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final raw = await widget.repo.store.meta('audio_preferences');
      final settings = jsonDecode(raw ?? 'null');
      if (settings is Map) {
        if (settings['voices'] is Map) {
          for (final entry in (settings['voices'] as Map).entries) {
            if (entry.key is String && entry.value is String) {
              preferredVoices[entry.key as String] = entry.value as String;
            }
          }
        }
      }
      await dictationLanguage.load();
      const supported = ['it-IT', 'es-ES', 'ca-ES', 'en-US'];
      if (supported.contains(dictationLanguage.value)) {
        locale = dictationLanguage.value;
      }
      final response = await transport.call('voices');
      installed = (response as List)
          .map((v) => SpeechVoice.fromMap(v as Map))
          .toList();
      refreshChoices();
    } catch (_) {
      // The page remains usable for downloading packs and retrying inventory.
    }
    if (mounted) setState(() => loading = false);
  }

  void refreshChoices() {
    voices = voicesForLanguage(installed, locale);
    selectedVoice =
        voices.where((v) => v.id == preferredVoices[locale]).firstOrNull?.id ??
        voices.firstOrNull?.id;
  }

  Future<void> save() async {
    if (selectedVoice != null) preferredVoices[locale] = selectedVoice!;
    await widget.repo.store.setMeta(
      'audio_preferences',
      jsonEncode({'version': 3, 'voices': preferredVoices}),
    );
  }

  Future<void> selectLocale(String? value) async {
    if (value == null) return;
    await dictationLanguage.choose(value);
    if (!mounted) return;
    setState(() {
      locale = value;
      refreshChoices();
    });
    await save();
  }

  Future<void> selectVoice(String? value) async {
    if (value == null) return;
    setState(() {
      selectedVoice = value;
    });
    await save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr(context, 'Audio settings'))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DropdownButtonFormField<String>(
          initialValue: locale,
          isExpanded: true,
          decoration: InputDecoration(labelText: copy.text('language')),
          items: [
            for (final value in ['it-IT', 'es-ES', 'ca-ES', 'en-US'])
              DropdownMenuItem(
                value: value,
                child: Text(speechLanguageLabel(value)),
              ),
          ],
          onChanged: loading ? null : selectLocale,
        ),
        const SizedBox(height: 16),
        if (loading)
          Text(copy.text('loading'))
        else if (voices.isEmpty)
          Text(copy.text('unavailable'))
        else
          DropdownButtonFormField<String>(
            initialValue: selectedVoice,
            isExpanded: true,
            decoration: InputDecoration(labelText: copy.text('voice_model')),
            items: [
              for (final voice in voices)
                DropdownMenuItem(
                  value: voice.id,
                  child: Text(
                    '${voice.name} · ${voice.locale}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: selectVoice,
          ),
        const SizedBox(height: 20),
        TextButton.icon(
          icon: const Icon(Icons.download_outlined),
          label: Text(tr(context, 'Offline reading voices')),
          onPressed: () async {
            await showVoicePacks(context);
            if (mounted) {
              setState(() => loading = true);
              await load();
            }
          },
        ),
        Text(copy.text('audio_language_hint')),
      ],
    ),
  );
}
