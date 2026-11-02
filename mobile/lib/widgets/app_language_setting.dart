import 'package:flutter/material.dart';

import '../l10n/app_language.dart';
import '../l10n/app_localizations.dart';

class AppLanguageSetting extends StatelessWidget {
  const AppLanguageSetting({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguage,
    builder: (context, value, _) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey(value),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr(context, 'App language'),
          prefixIcon: const Icon(Icons.language),
        ),
        items: [
          for (final choice in AppLanguage.choices)
            DropdownMenuItem(
              value: choice,
              child: Text(switch (choice) {
                'it' => 'Italiano',
                'ca' => 'Català',
                'es' => 'Español',
                'en' => 'English',
                _ => tr(context, 'Use phone language'),
              }),
            ),
        ],
        onChanged: (choice) async {
          if (choice == null) return;
          try {
            await appLanguage.choose(choice);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    tr(
                      context,
                      'Language changed for this session, but could not be saved.',
                    ),
                  ),
                ),
              );
            }
          }
        },
      ),
    ),
  );
}
