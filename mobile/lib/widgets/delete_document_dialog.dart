import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

Future<bool> confirmDeleteDocument(
  BuildContext context, {
  bool source = false,
  bool external = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          external
              ? tr(context, "Delete source and notes?")
              : source
              ? tr(context, "Delete file and source notes?")
              : tr(context, "Delete document?"),
        ),
        content: Text(
          external
              ? tr(
                  context,
                  'This deletes the source and its notes notebook. Historical copies already attached to writing documents remain available. This cannot be undone.',
                )
              : source
              ? tr(
                  context,
                  "This deletes the saved source, its original file, all linked notes, highlights and its notes notebook. This cannot be undone. Historical copies already attached to other writing documents remain in those documents.",
                )
              : tr(
                  context,
                  "This deletes this writing document and its attachments. Source notes and other documents remain available. This cannot be undone.",
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, "Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, "Delete")),
          ),
        ],
      ),
    ) ??
    false;
