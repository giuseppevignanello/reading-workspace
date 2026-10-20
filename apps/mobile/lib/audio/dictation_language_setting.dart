import 'package:flutter/material.dart';

import 'dictation_language.dart';
import 'speech_copy.dart';

class DictationLanguageSetting extends StatelessWidget {
  final DictationLanguage preferences;
  final bool enabled;
  const DictationLanguageSetting({
    super.key,
    required this.preferences,
    this.enabled = true,
  });
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: preferences,
    builder: (context, locale, _) => DropdownButtonFormField<String>(
      isExpanded: true,
      key: ValueKey(locale),
      initialValue: locale,
      decoration: InputDecoration(
        labelText: SpeechCopy().text('dictation_language'),
      ),
      items: speechLocales.entries
          .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
          .toList(),
      onChanged: !enabled
          ? null
          : (value) async {
              if (value == null) return;
              try {
                await preferences.choose(value);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(SpeechCopy().text('preferences_unsaved')),
                    ),
                  );
                }
              }
            },
    ),
  );
}
