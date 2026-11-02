import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'note_editor.dart';

/// Notebook entries show only the user's note; provenance stays stored separately.
class SourceNotebookEntry extends StatelessWidget {
  final Map<String, dynamic> note;
  final VoidCallback onOpen, onEdit, onAdd;
  final VoidCallback? onDelete;
  const SourceNotebookEntry({
    super.key,
    required this.note,
    required this.onOpen,
    required this.onEdit,
    required this.onAdd,
    this.onDelete,
  });
  @override
  Widget build(BuildContext context) => Card.outlined(
    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(onTap: onOpen, child: NoteBody(note['body'])),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.link, size: 18),
                label: Text(tr(context, 'See reference')),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(tr(context, 'Edit note')),
              ),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.post_add, size: 18),
                label: Text(tr(context, 'Add to document')),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: tr(context, 'Delete note'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
