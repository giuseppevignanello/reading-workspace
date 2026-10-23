import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../data/shared_notes.dart';
import 'note_editor.dart';
import 'document_export_dialog.dart';
import 'delete_note_dialog.dart';
import 'delete_document_dialog.dart';
import 'note_reference_button.dart';

class WorkspaceNoteEditor extends StatefulWidget {
  final WorkspaceRepository repo;
  final Map<String, dynamic> note;
  final Future<void> Function(Map<String, dynamic>)? onOpenSource;
  const WorkspaceNoteEditor({
    super.key,
    required this.repo,
    required this.note,
    this.onOpenSource,
  });
  @override
  State<WorkspaceNoteEditor> createState() => _WorkspaceNoteEditorState();
}

class _WorkspaceNoteEditorState extends State<WorkspaceNoteEditor> {
  late Map<String, dynamic> note = widget.note;
  late final text = TextEditingController(
    text: draft ? draftAuthoredBody(note) : note['body'],
  );
  late final title = TextEditingController(text: note['title'] ?? '');
  List<Map<String, dynamic>> notes = [];
  bool busy = false;
  String? error, status;
  bool get draft => note['metadata_json']?['kind'] == 'draft';
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload({bool refreshNote = false}) async {
    final all = await widget.repo.store.all('notes');
    final fresh = await widget.repo.store.get('notes', note['id']);
    if (mounted) {
      setState(() {
        notes = all;
        if (refreshNote) note = fresh ?? note;
      });
    }
  }

  @override
  void dispose() {
    text.dispose();
    title.dispose();
    super.dispose();
  }

  Future<void> action(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(Map<String, dynamic> source) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkspaceNoteEditor(
          repo: widget.repo,
          note: source,
          onOpenSource: widget.onOpenSource,
        ),
      ),
    );
    await reload(refreshNote: true);
  }

  Widget referenceButton(
    Map<String, dynamic> reference,
    Map<String, dynamic>? source,
  ) => NoteReferenceButton(
    reference: reference,
    onOpenSource: widget.onOpenSource == null || source?['document_id'] == null
        ? null
        : () async {
            final doc = await widget.repo.store.get(
              'documents',
              source!['document_id'],
            );
            if (!mounted) return;
            if (doc == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('The source is not available on this device.'),
                ),
              );
              return;
            }
            await widget.onOpenSource!({
              ...doc,
              'open_passage_id': reference['locator_json']?['passage_id'],
            });
          },
  );

  @override
  Widget build(BuildContext context) {
    final refs = note['metadata_json']?['references'] as List? ?? [];
    return Scaffold(
      appBar: AppBar(
        title: Text(draft ? 'Edit document' : 'Edit note'),
        actions: [
          IconButton(
            tooltip: 'Export document',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: busy
                ? null
                : () => exportDocument(context, widget.repo, note),
          ),
          IconButton(
            tooltip: draft ? 'Delete document' : 'Delete note',
            icon: const Icon(Icons.delete_outline),
            onPressed: busy
                ? null
                : () async {
                    final confirmed = draft
                        ? await confirmDeleteDocument(context)
                        : await confirmDeleteNote(context);
                    if (!confirmed || !mounted) return;
                    await action(() async {
                      await widget.repo.deleteNote(note);
                      if (context.mounted) Navigator.pop(context);
                    });
                  },
          ),
          TextButton(
            onPressed: busy
                ? null
                : () => action(() async {
                    await widget.repo.updateNote(
                      note,
                      text.text,
                      title: draft ? title.text : null,
                    );
                    if (context.mounted) Navigator.pop(context);
                  }),
            child: const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
              if (status != null) Text(status!),
              if (draft)
                TextField(
                  controller: title,
                  enabled: !busy,
                  maxLength: 255,
                  decoration: const InputDecoration(
                    labelText: 'Document title',
                  ),
                ),
              if (!draft && note['metadata_json']?['source_reference'] is Map)
                referenceButton(
                  Map<String, dynamic>.from(
                    note['metadata_json']['source_reference'],
                  ),
                  note,
                ),
              if (!draft)
                const Text(
                  'Changes update this note in every attached document.',
                ),
              Expanded(
                child: NoteTextEditor(
                  controller: text,
                  beforeDictation: () async => widget.repo.editable(),
                  label: draft ? 'Document text' : 'Note text',
                  expands: true,
                  enabled: !busy,
                ),
              ),
              if (!draft)
                TextButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Duplicate as independent note'),
                  onPressed: busy
                      ? null
                      : () => action(() async {
                          final copy = await widget.repo.duplicateNote(
                            note,
                            body: text.text,
                          );
                          final fresh = await widget.repo.store.get(
                            'notes',
                            copy['id'],
                          );
                          if (!mounted) return;
                          setState(() {
                            note = fresh ?? copy;
                            status = 'Independent copy created. You are editing the copy.';
                          });
                        }),
                ),
              if (draft && refs.isNotEmpty)
                SizedBox(
                  height: 240,
                  child: ListView(
                    children: [
                      for (var i = 0; i < refs.length; i++)
                        Builder(
                          builder: (context) {
                            final source = attachedNote(refs[i], notes);
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    NoteBody(
                                      source?['body'] ??
                                          refs[i]['note_body'] ??
                                          '',
                                    ),
                                    referenceButton(
                                      Map<String, dynamic>.from(
                                        source?['metadata_json']?['source_reference'] ??
                                            refs[i],
                                      ),
                                      source,
                                    ),
                                    if (source == null)
                                      const Text(
                                        'Historical copy — source note unavailable or ambiguous.',
                                      ),
                                    if (source != null)
                                      Wrap(
                                        children: [
                                          TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => edit(source),
                                            child: const Text('Edit note'),
                                          ),
                                          TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => action(() async {
                                                    final copy = await widget
                                                        .repo
                                                        .duplicateNote(
                                                          source,
                                                          draft: note,
                                                          referenceIndex: i,
                                                        );
                                                    await reload();
                                                    if (mounted) {
                                                      await edit(copy);
                                                    }
                                                  }),
                                            child: const Text(
                                              'Duplicate for this document',
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
