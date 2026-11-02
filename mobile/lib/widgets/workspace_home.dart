import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'note_editor.dart';
import 'featured_image.dart';
import 'workspace_style.dart';

/// Home only presents existing records; all actions use the workspace flow.
class WorkspaceHome extends StatelessWidget {
  final List<Map<String, dynamic>> documents, notes;
  final Widget Function(List<Map<String, dynamic>>) documentList;
  final void Function(Map<String, dynamic>) onOpen, onNote;
  final VoidCallback onLibrary, onDocuments, onAddLink, onImport;
  final VoidCallback? onAddExternalSource;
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
    this.onAddExternalSource,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Local IDs are negative creation microseconds; SQLite's descending ID
    // order otherwise puts the oldest local notes first. Never reorder storage.
    final orderedNotes = [...notes]
      ..sort((a, b) {
        final aId = a['id'] as int? ?? 0;
        final bId = b['id'] as int? ?? 0;
        if (aId < 0 && bId < 0) return aId.compareTo(bId);
        if (aId < 0) return -1;
        if (bId < 0) return 1;
        return bId.compareTo(aId);
      });
    final recentDocuments = orderedNotes
        .where((n) => n['metadata_json']?['kind'] == 'draft')
        .take(3)
        .toList();
    final recentNotes = orderedNotes
        .where((n) => n['metadata_json']?['kind'] != 'draft')
        .take(3)
        .toList();
    final reading = documents
        .where((d) => d['reading_status'] == 'reading')
        .take(3)
        .toList();
    Widget heading(String title, {String? action, VoidCallback? onAction}) =>
        WorkspaceSection(
          title: title,
          action: action == null
              ? null
              : TextButton(onPressed: onAction, child: Text(action)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkspaceHeader(
          title: tr(context, 'Your reading space'),
          icon: Icons.auto_stories_rounded,
          actions: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: onLibrary,
                icon: const Icon(Icons.library_books_outlined, size: 18),
                label: Text(tr(context, 'Library')),
              ),
              FilledButton.tonalIcon(
                onPressed: onDocuments,
                icon: const Icon(Icons.edit_document, size: 18),
                label: Text(tr(context, 'Documents')),
              ),
            ],
          ),
        ),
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
                  tr(context, "Your library starts here"),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    context,
                    "Save a link, import a file or add a paper book.",
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (onAddExternalSource != null)
                      OutlinedButton.icon(
                        onPressed: busy ? null : onAddExternalSource,
                        icon: const Icon(Icons.menu_book_outlined),
                        label: Text(tr(context, "Source without a file")),
                      ),
                    FilledButton.icon(
                      onPressed: busy ? null : onAddLink,
                      icon: const Icon(Icons.add_link),
                      label: Text(tr(context, "Save a link")),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onImport,
                      icon: const Icon(Icons.upload_file),
                      label: Text(tr(context, "Import file")),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (reading.isNotEmpty) ...[
          heading(tr(context, "Continue reading")),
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
                          (doc['publisher'] ??
                                  statusLabel(
                                    context,
                                    '${doc['type'] ?? 'Source'}',
                                  ))
                              .toString()
                              .replaceAll('_', ' ')
                              .toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FeaturedImage(doc),
                        Text(doc['title'], style: theme.textTheme.titleLarge),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(context, "Resume reading"),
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
            tr(context, "Recently saved"),
            action: tr(context, "View library"),
            onAction: onLibrary,
          ),
          WorkspacePanel(child: documentList(documents.take(8).toList())),
        ],
        if (recentDocuments.isNotEmpty) ...[
          heading(
            tr(context, 'Recent documents'),
            action: tr(context, 'Open documents'),
            onAction: onDocuments,
          ),
          for (final document in recentDocuments)
            _HomeEntry(
              icon: Icons.edit_document,
              title: (document['title'] as String?)?.trim().isNotEmpty == true
                  ? document['title'] as String
                  : tr(context, 'Untitled document'),
              detail: noteSummary(document['body'] ?? ''),
              onTap: () => onNote(document),
            ),
        ],
        if (recentNotes.isNotEmpty) ...[
          heading(
            tr(context, 'Recent notes'),
            action: tr(context, 'View all'),
            onAction: onDocuments,
          ),
          for (final note in recentNotes)
            _HomeEntry(
              icon: Icons.format_quote_rounded,
              title: noteSummary(note['body'] ?? '').trim().isEmpty
                  ? tr(context, 'Empty note')
                  : noteSummary(note['body'] ?? ''),
              detail: _sourceTitle(note),
              onTap: () => onNote(note),
            ),
        ],
      ],
    );
  }

  String? _sourceTitle(Map<String, dynamic> note) {
    final sourceId = note['document_id'];
    if (sourceId != null) {
      for (final source in documents) {
        if (source['id'] == sourceId) {
          final title = (source['title'] as String?)?.trim();
          if (title != null && title.isNotEmpty) return title;
        }
      }
    }
    final title = note['metadata_json']?['source_reference']?['title'];
    return title is String && title.trim().isNotEmpty ? title.trim() : null;
  }
}

class _HomeEntry extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  const _HomeEntry({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: colors.onSecondaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(height: 1.4),
                    ),
                    if (detail != null && detail!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        detail!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
