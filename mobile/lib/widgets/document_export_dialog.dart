import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/document_export.dart';
import '../data/repository.dart';
import '../data/save_document_export.dart';

Future<void> exportDocument(
  BuildContext context,
  WorkspaceRepository repo,
  Map<String, dynamic> document,
) async {
  final dialogTitle = tr(context, 'Export document');
  var format = 'pdf';
  var references = true;
  var sourceText = false;
  final source = !document.containsKey('body');
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(tr(context, "Export document")),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: format,
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                decoration: InputDecoration(labelText: tr(context, "Format")),
                items: ['pdf', 'doc', 'txt', 'md']
                    .map(
                      (f) => DropdownMenuItem(
                        value: f,
                        child: Text(
                          f == 'doc'
                              ? tr(context, 'DOC (Word-compatible RTF)')
                              : f.toUpperCase(),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => format = v!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, "Include references and highlights")),
                subtitle: Text(
                  tr(context, "Separate numbered references from your notes."),
                ),
                value: references,
                onChanged: (v) => setState(() => references = v),
              ),
              if (source)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr(context, "Include source text")),
                  value: sourceText,
                  onChanged: (v) => setState(() => sourceText = v),
                ),
              Text(
                tr(
                  context,
                  "Exports current saved content. Source files and notes are preserved.",
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, "Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, "Export")),
          ),
        ],
      ),
    ),
  );
  if (accepted != true) return;
  try {
    final projection = DocumentExport.build(
      document: document,
      documents: await repo.store.all('documents'),
      notes: await repo.store.all('notes'),
      highlights: await repo.store.all('highlights'),
      references: references,
      sourceText: sourceText,
    );
    final bytes = await projection.bytes(format);
    await saveDocumentExport(
      format: format,
      dialogTitle: dialogTitle,
      fileName: documentExportFileName(projection.title, format),
      bytes: bytes,
    );
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, "Export failed: {v0}", [errorText(context, error)]),
          ),
        ),
      );
    }
  }
}
