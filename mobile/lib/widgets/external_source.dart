import 'featured_image.dart';
import 'workspace_style.dart';

import 'package:flutter/material.dart';

import '../audio/dictation_dialog.dart';
import '../audio/native_speech.dart';
import '../audio/speech_copy.dart';
import '../audio/voice_note.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'note_editor.dart';
import 'workspace_note_editor.dart';

class ExternalSourceDialog extends StatefulWidget {
  final WorkspaceRepository repo;
  const ExternalSourceDialog({super.key, required this.repo});
  @override
  State<ExternalSourceDialog> createState() => _ExternalSourceDialogState();
}

class _ExternalSourceDialogState extends State<ExternalSourceDialog> {
  final title = TextEditingController(),
      author = TextEditingController(),
      citation = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    author.dispose();
    citation.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final source = await widget.repo.createExternalSource(
        title.text,
        author: author.text,
        citation: citation.text,
      );
      if (mounted) Navigator.pop(context, source);
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(tr(context, 'Add a source without a file')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  context,
                  'Keep notes on a paper book or any source outside the app.',
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: title,
                autofocus: true,
                enabled: !saving,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: tr(context, 'Source title'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: author,
                enabled: !saving,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: tr(context, 'Author (optional)'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: citation,
                enabled: !saving,
                maxLength: 2000,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: tr(
                    context,
                    'Edition or bibliographic details (optional)',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(tr(context, 'Cancel')),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(tr(context, saving ? 'Saving…' : 'Create notebook')),
        ),
      ],
    ),
  );
}

class ExternalSourceNotebook extends StatefulWidget {
  final WorkspaceRepository repo;
  final Map<String, dynamic> source;
  final Future<void> Function(Map<String, dynamic>) onAddToDocument;
  final SpeechTransport? speechTransport;
  const ExternalSourceNotebook({
    super.key,
    required this.repo,
    required this.source,
    required this.onAddToDocument,
    this.speechTransport,
  });
  @override
  State<ExternalSourceNotebook> createState() => _ExternalSourceNotebookState();
}

class _ExternalSourceNotebookState extends State<ExternalSourceNotebook> {
  Map<String, dynamic>? updatedSource;
  List<Map<String, dynamic>> notes = [];
  String? error;
  bool capturing = false;
  Widget? voiceCapture;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final fresh = await widget.repo.store.get(
        'documents',
        widget.source['id'],
      );
      final all = await widget.repo.store.all('notes');
      if (mounted) {
        setState(() {
          updatedSource = fresh;
          notes = all
              .where((n) => n['document_id'] == widget.source['id'])
              .toList();
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
    }
  }

  Future<void> edit([Map<String, dynamic>? note]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => note == null
            ? ExternalNoteComposer(
                repo: widget.repo,
                source: widget.source,
                onAddToDocument: widget.onAddToDocument,
              )
            : WorkspaceNoteEditor(repo: widget.repo, note: note),
      ),
    );
    await reload();
  }

  void speakNote() {
    if (capturing) return;
    try {
      widget.repo.editable();
      setState(() {
        error = null;
        capturing = true;
        voiceCapture = DictationDialog(
          key: UniqueKey(),
          transport: widget.speechTransport ?? NativeSpeech.instance,
          inlineCapture: true,
          onCaptured: reviewTranscription,
        );
      });
    } catch (e) {
      setState(() => error = errorText(context, e));
    }
  }

  Future<void> reviewTranscription(String? text) async {
    if (!mounted) return;
    final repository = widget.repo;
    final sourceId = widget.source['id'] as int;
    final changedMessage = tr(
      context,
      'Source or workspace changed; transcription is retained.',
    );
    setState(() => voiceCapture = null);
    Map<String, dynamic>? saved;
    try {
      if (text == null || text.isEmpty) return;
      await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DictationDialog(
          transport: widget.speechTransport ?? NativeSpeech.instance,
          speechOnly: true,
          reviewOnly: true,
          initialText: text,
          onSave: (transcript) async {
            if (saved != null) return;
            if (!mounted ||
                !identical(widget.repo, repository) ||
                widget.source['id'] != sourceId) {
              throw StateError(changedMessage);
            }
            saved = await repository.createNote(
              voiceNoteBody(transcript),
              documentId: sourceId,
            );
          },
        ),
      );
      if (saved != null) await reload();
    } finally {
      if (mounted) setState(() => capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Source notebook')),
        actions: [
          IconButton(
            tooltip: tr(context, 'Set featured image'),
            icon: const Icon(Icons.image_outlined),
            onPressed: () async {
              await chooseFeaturedImage(
                context,
                widget.repo,
                widget.source['id'],
              );
              await reload();
            },
          ),
        ],
      ),
      bottomNavigationBar: voiceCapture,
      floatingActionButton: capturing
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'external-speak-note',
                  onPressed: speakNote,
                  icon: const Icon(Icons.mic_none),
                  label: Text(SpeechCopy().text('speak_note')),
                ),
                const SizedBox(height: 12),
                FloatingActionButton.extended(
                  onPressed: edit,
                  icon: const Icon(Icons.edit_note),
                  label: Text(tr(context, 'New note')),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 190),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            WorkspaceHeader(
              title: widget.source['title'],
              icon: Icons.menu_book_outlined,
              actions: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(context, 'Source without a file')),
                  const SizedBox(height: 8),
                  FeaturedImage(updatedSource ?? widget.source),
                  for (final detail in [
                    widget.source['author'],
                    widget.source['metadata_json']?['citation'],
                  ])
                    if (detail != null && detail.toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('$detail'),
                      ),
                ],
              ),
            ),
            WorkspaceSection(title: tr(context, 'Notes')),
            if (error != null)
              Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            if (notes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  tr(
                    context,
                    'Capture an idea, then add it to a document alongside your other sources.',
                  ),
                ),
              ),
            for (final note in notes)
              Card.outlined(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((note['metadata_json']?['source_reference']?['location'] ??
                              '')
                          .toString()
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            note['metadata_json']['source_reference']['location'],
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      NoteBody(note['body']),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: capturing ? null : () => edit(note),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text(tr(context, 'Edit note')),
                          ),
                          TextButton.icon(
                            onPressed: capturing
                                ? null
                                : () => widget.onAddToDocument(note),
                            icon: const Icon(Icons.post_add, size: 18),
                            label: Text(tr(context, 'Add to document')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ExternalNoteComposer extends StatefulWidget {
  final WorkspaceRepository repo;
  final Map<String, dynamic> source;
  final Future<void> Function(Map<String, dynamic>) onAddToDocument;
  const ExternalNoteComposer({
    super.key,
    required this.repo,
    required this.source,
    required this.onAddToDocument,
  });
  @override
  State<ExternalNoteComposer> createState() => _ExternalNoteComposerState();
}

class _ExternalNoteComposerState extends State<ExternalNoteComposer> {
  final body = TextEditingController(), location = TextEditingController();
  bool saving = false, leaving = false;
  String? error;
  Map<String, dynamic>? saved;
  @override
  void initState() {
    super.initState();
    body.addListener(redraw);
    location.addListener(redraw);
  }

  void redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    body.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    if (saving) return;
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

  Future<void> save({bool attach = false}) async {
    if (saving || body.text.trim().isEmpty) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (saved == null) {
        saved = await widget.repo.createNote(
          body.text,
          documentId: widget.source['id'],
          externalLocation: location.text,
        );
      } else if (saved!['body'] != body.text) {
        await widget.repo.updateNote(saved!, body.text);
        saved = await widget.repo.store.get('notes', saved!['id']);
      }
      if (attach) await widget.onAddToDocument(saved!);
      if (mounted) {
        setState(() => leaving = true);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: leaving || (!saving && body.text.isEmpty && location.text.isEmpty),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) leave();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(tr(context, 'New note'))),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.source['title'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: location,
                enabled: !saving && saved == null,
                maxLength: 255,
                decoration: InputDecoration(
                  labelText: tr(context, 'Page or chapter (optional)'),
                  hintText: tr(context, 'e.g. pp. 24–26, chapter 3'),
                  prefixIcon: const Icon(Icons.bookmark_border),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Expanded(
                child: NoteTextEditor(
                  controller: body,
                  label: tr(context, 'Note text'),
                  expands: true,
                  enabled: !saving,
                  beforeDictation: () async => widget.repo.editable(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: saving || body.text.trim().isEmpty
                        ? null
                        : () => save(attach: true),
                    icon: const Icon(Icons.post_add),
                    label: Text(tr(context, 'Save and add to document')),
                  ),
                  FilledButton.icon(
                    onPressed: saving || body.text.trim().isEmpty ? null : save,
                    icon: const Icon(Icons.check),
                    label: Text(tr(context, saving ? 'Saving…' : 'Save note')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
