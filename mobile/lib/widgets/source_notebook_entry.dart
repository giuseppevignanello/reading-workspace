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
  Widget build(BuildContext context) => ListTile(
    title: NoteBody(note['body']),
    subtitle: TextButton.icon(
      onPressed: onOpen,
      icon: const Icon(Icons.link, size: 16),
      label: const Text('See reference'),
    ),
    onTap: onOpen,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onDelete != null)
          IconButton(
            tooltip: 'Delete note',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        IconButton(
          tooltip: 'Edit note',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_note),
        ),
        IconButton(
          tooltip: 'Add to document',
          onPressed: onAdd,
          icon: const Icon(Icons.post_add),
        ),
      ],
    ),
  );
}
