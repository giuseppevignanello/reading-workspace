import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/document_export.dart';
import '../data/repository.dart';

Future<void> exportDocument(
  BuildContext context,
  WorkspaceRepository repo,
  Map<String, dynamic> document,
) async {
  var format = 'pdf';
  var references = true;
  var sourceText = false;
  final source = !document.containsKey('body');
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Export document'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: format,
                decoration: const InputDecoration(labelText: 'Format'),
                items: ['pdf', 'doc', 'txt', 'md']
                    .map(
                      (f) => DropdownMenuItem(
                        value: f,
                        child: Text(
                          f == 'doc'
                              ? 'DOC (Word-compatible RTF)'
                              : f.toUpperCase(),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => format = v!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include references and highlights'),
                subtitle: const Text(
                  'Separate numbered references from your notes.',
                ),
                value: references,
                onChanged: (v) => setState(() => references = v),
              ),
              if (source)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Include source text'),
                  value: sourceText,
                  onChanged: (v) => setState(() => sourceText = v),
                ),
              const Text(
                'Exports current saved content. Source files and notes are preserved.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Export'),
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
    final name = projection.title
        .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_')
        .trim();
    await FilePicker.saveFile(
      dialogTitle: 'Export document',
      fileName: '${name.isEmpty ? 'document' : name}.$format',
      bytes: bytes,
    );
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Export failed: $error')));
    }
  }
}
