import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../data/shared_notes.dart';
import 'note_editor.dart';
import 'document_export_dialog.dart';
import 'delete_note_dialog.dart';
import 'delete_document_dialog.dart';
import 'note_reference_button.dart';
import 'document_destination_picker.dart';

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
  late final location = TextEditingController(
    text: note['metadata_json']?['source_reference']?['location'] ?? '',
  );
  bool busy = false, leaving = false;
  bool get external =>
      note['metadata_json']?['source_reference']?['kind'] == 'external';
  bool get dirty =>
      text.text != (draft ? draftAuthoredBody(note) : note['body']) ||
      (draft && title.text != (note['title'] ?? '')) ||
      (external &&
          location.text !=
              (note['metadata_json']?['source_reference']?['location'] ?? ''));
  void redraw() {
    if (mounted) setState(() {});
  }

  Future<void> leave() async {
    if (busy) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'Discard unsaved note changes?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, 'Discard')),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => leaving = true);
      Navigator.pop(context);
    }
  }

  Future<void> save({bool attach = false}) => action(() async {
    await widget.repo.updateNote(
      note,
      text.text,
      title: draft ? title.text : null,
      externalLocation: external ? location.text : null,
    );
    final fresh = await widget.repo.store.get('notes', note['id']);
    if (!mounted) return;
    setState(() => note = fresh ?? note);
    if (attach) {
      final drafts = (await widget.repo.store.all('notes'))
          .where((n) => n['metadata_json']?['kind'] == 'draft')
          .toList();
      if (!mounted) return;
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => DocumentDestinationPicker(
          repo: widget.repo,
          note: note,
          drafts: drafts,
        ),
      );
    } else if (mounted) {
      setState(() => leaving = true);
      Navigator.pop(context);
    }
  });
  String? error, status;
  bool get draft => note['metadata_json']?['kind'] == 'draft';
  @override
  void initState() {
    super.initState();
    text.addListener(redraw);
    title.addListener(redraw);
    location.addListener(redraw);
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
    location.dispose();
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
      if (mounted) setState(() => error = errorText(context, e));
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
                SnackBar(
                  content: Text(
                    tr(context, "The source is not available on this device."),
                  ),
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
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final refs = note['metadata_json']?['references'] as List? ?? [];
    return PopScope(
      canPop: leaving || (!busy && !dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            draft ? tr(context, "Edit document") : tr(context, "Edit note"),
          ),
          actions: [
            IconButton(
              tooltip: tr(context, "Export document"),
              icon: const Icon(Icons.file_download_outlined),
              onPressed: busy
                  ? null
                  : () => exportDocument(context, widget.repo, note),
            ),
            IconButton(
              tooltip: draft
                  ? tr(context, "Delete document")
                  : tr(context, "Delete note"),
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
                        if (context.mounted) {
                          setState(() => leaving = true);
                          Navigator.pop(context);
                        }
                      });
                    },
            ),
            TextButton(
              onPressed: busy || (!draft && text.text.trim().isEmpty)
                  ? null
                  : save,
              child: Text(tr(context, "Save")),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(keyboardOpen ? 12 : 20),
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
                    decoration: InputDecoration(
                      labelText: tr(context, "Document title"),
                    ),
                  ),
                if (!draft && note['metadata_json']?['source_reference'] is Map)
                  referenceButton(
                    Map<String, dynamic>.from(
                      note['metadata_json']['source_reference'],
                    ),
                    note,
                  ),
                if (!draft && !keyboardOpen)
                  Text(
                    tr(
                      context,
                      "Changes update this note in every attached document.",
                    ),
                  ),
                if (external)
                  TextField(
                    controller: location,
                    enabled: !busy,
                    maxLength: 255,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Page or chapter (optional)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                Expanded(
                  child: NoteTextEditor(
                    controller: text,
                    beforeDictation: () async => widget.repo.editable(),
                    label: draft
                        ? tr(context, "Document text")
                        : tr(context, "Note text"),
                    expands: true,
                    keyboardVisible: keyboardOpen,
                    enabled: !busy,
                  ),
                ),
                if (!draft && note['document_id'] != null)
                  FilledButton.icon(
                    onPressed: busy || text.text.trim().isEmpty
                        ? null
                        : () => save(attach: true),
                    icon: const Icon(Icons.post_add),
                    label: Text(tr(context, 'Save and add to document')),
                  ),
                if (!draft && !keyboardOpen)
                  TextButton.icon(
                    icon: const Icon(Icons.copy),
                    label: Text(tr(context, "Duplicate as independent note")),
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
                              status = tr(
                                context,
                                "Independent copy created. You are editing the copy.",
                              );
                            });
                          }),
                  ),
                if (draft && refs.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(Icons.library_books_outlined),
                    label: Text(
                      tr(context, 'Attached notes ({v0})', [refs.length]),
                    ),
                    onPressed: () async {
                      FocusManager.instance.primaryFocus?.unfocus();
                      await showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        isScrollControlled: true,
                        builder: (context) => SafeArea(
                          child: SizedBox(
                            height: MediaQuery.sizeOf(context).height * .7,
                            child: ListView(
                              children: [
                                for (var i = 0; i < refs.length; i++)
                                  Builder(
                                    builder: (context) {
                                      final source = attachedNote(
                                        refs[i],
                                        notes,
                                      );
                                      return Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                                Text(
                                                  tr(
                                                    context,
                                                    "Historical copy — source note unavailable or ambiguous.",
                                                  ),
                                                ),
                                              if (source != null)
                                                Wrap(
                                                  children: [
                                                    TextButton(
                                                      onPressed: busy
                                                          ? null
                                                          : () {
                                                              Navigator.pop(
                                                                context,
                                                              );
                                                              edit(source);
                                                            },
                                                      child: Text(
                                                        tr(
                                                          context,
                                                          "Edit note",
                                                        ),
                                                      ),
                                                    ),
                                                    TextButton(
                                                      onPressed: busy
                                                          ? null
                                                          : () => action(() async {
                                                              Navigator.pop(
                                                                context,
                                                              );
                                                              final copy = await widget
                                                                  .repo
                                                                  .duplicateNote(
                                                                    source,
                                                                    draft: note,
                                                                    referenceIndex:
                                                                        i,
                                                                  );
                                                              await reload();
                                                              if (mounted) {
                                                                await edit(
                                                                  copy,
                                                                );
                                                              }
                                                            }),
                                                      child: Text(
                                                        tr(
                                                          context,
                                                          "Duplicate for this document",
                                                        ),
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
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
