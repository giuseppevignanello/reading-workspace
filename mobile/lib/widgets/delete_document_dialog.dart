import 'package:flutter/material.dart';

Future<bool> confirmDeleteDocument(
  BuildContext context, {
  bool source = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          source ? 'Delete file and source notes?' : 'Delete document?',
        ),
        content: Text(
          source
              ? 'This deletes the saved source, its original file, all linked notes, highlights and its notes notebook. This cannot be undone. Historical copies already attached to other writing documents remain in those documents.'
              : 'This deletes this writing document and its attachments. Source notes and other documents remain available. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;
