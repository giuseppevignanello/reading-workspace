import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

/// Shared wording for deleting the canonical note from any entry point.
Future<bool> confirmDeleteNote(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, "Delete note?")),
        content: Text(
          tr(
            context,
            "This removes the note from your source, reading view and note lists. Documents that use it keep a historical copy. Unsaved changes to this note will be discarded.",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, "Cancel")),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, "Delete note")),
          ),
        ],
      ),
    ) ??
    false;
