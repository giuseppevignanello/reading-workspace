import 'package:flutter/material.dart';

import 'note_editor.dart';

/// Home only presents existing records; all actions use the workspace flow.
class WorkspaceHome extends StatelessWidget {
  final List<Map<String, dynamic>> documents, notes;
  final Widget Function(List<Map<String, dynamic>>) documentList;
  final void Function(Map<String, dynamic>) onOpen, onNote;
  final VoidCallback onLibrary, onDocuments, onAddLink, onImport;
  final bool busy;

  const WorkspaceHome({
    super.key,
    required this.documents,
    required this.notes,
    required this.documentList,
    required this.onOpen,
    required this.onNote,
    required this.onLibrary,
    required this.onDocuments,
    required this.onAddLink,
    required this.onImport,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reading = documents
        .where((d) => d['reading_status'] == 'reading')
        .take(3)
        .toList();
    Widget heading(String title, {String? action, VoidCallback? onAction}) =>
        Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 12),
          child: Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              if (action != null)
                TextButton(onPressed: onAction, child: Text(action)),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your reading space', style: theme.textTheme.headlineMedium),
        if (documents.isEmpty)
          Container(
            margin: const EdgeInsets.only(top: 24),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.auto_stories_outlined,
                  size: 36,
                  color: colors.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  'Your library starts here',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text('Save a link or import a PDF, EPUB or text file.'),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : onAddLink,
                      icon: const Icon(Icons.add_link),
                      label: const Text('Save a link'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onImport,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Import file'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (reading.isNotEmpty) ...[
          heading('Continue reading'),
          for (final doc in reading)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card.filled(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onOpen(doc),
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (doc['publisher'] ?? doc['type'] ?? 'Source')
                              .toString()
                              .replaceAll('_', ' ')
                              .toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(doc['title'], style: theme.textTheme.titleLarge),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Resume reading',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward,
                              size: 20,
                              color: colors.primary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
        if (documents.isNotEmpty) ...[
          heading(
            'Recently saved',
            action: 'View library',
            onAction: onLibrary,
          ),
          documentList(documents.take(8).toList()),
        ],
        if (notes.isNotEmpty) ...[
          heading('Recent notes', action: 'View all', onAction: onDocuments),
          for (final note in notes.take(3))
            Card.outlined(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                title: Text(
                  note['title'] ?? 'Untitled note',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  noteSummary(note['body'] ?? ''),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onNote(note),
              ),
            ),
        ],
      ],
    );
  }
}
