import 'data/reader_appearance.dart';
import 'widgets/reader_appearance_panel.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:workmanager/workmanager.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data/api.dart';
import 'audio/native_speech.dart';
import 'audio/dictation_dialog.dart';
import 'audio/voice_note.dart';
import 'audio/speech_player.dart';
import 'audio/speech_text.dart';
import 'audio/speech_copy.dart';
import 'audio/dictation_language.dart';
import 'audio/dictation_language_setting.dart';
import 'data/app_appearance.dart';
import 'data/share_inbox.dart';
import 'data/store.dart';
import 'data/local_backup.dart';
import 'data/save_document_export.dart';

import 'package:sqflite/sqflite.dart' show getDatabasesPath, deleteDatabase;
import 'package:uuid/uuid.dart';

import 'data/repository.dart';
import 'data/local_content.dart';
import 'data/reading_checkpoint.dart';
import 'data/reading_preferences.dart';
import 'widgets/reading_preferences_panel.dart';
import 'widgets/capture_dialog.dart';
import 'widgets/workspace_home.dart';
import 'widgets/create_collection_dialog.dart';
import 'widgets/repeated_page_margins.dart';
import 'widgets/note_editor.dart';
import 'widgets/reader_text.dart';
import 'widgets/reader_annotations.dart';
import 'widgets/document_export_dialog.dart';
import 'widgets/passage_media.dart';
import 'widgets/delete_note_dialog.dart';
import 'widgets/delete_document_dialog.dart';
import 'widgets/reader_search.dart';
import 'widgets/paged_reader.dart';
import 'widgets/speed_reader.dart';
import 'widgets/guided_reader.dart';
import 'widgets/workspace_note_editor.dart';
import 'widgets/note_reference_button.dart';
import 'widgets/source_notebook_entry.dart';
import 'widgets/document_destination_picker.dart';

const secure = FlutterSecureStorage();
@pragma('vm:entry-point')
void backgroundSync() {
  Workmanager().executeTask((task, input) async => true);
}

Future<void> chooseDraft(
  BuildContext context,
  WorkspaceRepository repo,
  Map<String, dynamic> note,
) async {
  final drafts = (await repo.store.all('notes'))
      .where((n) => n['metadata_json']?['kind'] == 'draft')
      .toList();
  if (!context.mounted) return;
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        DocumentDestinationPicker(repo: repo, note: note, drafts: drafts),
  );
  if (added == true) {
    unawaited(repo.sync());
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Added to document')));
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  NativeSpeech.enableSessionCleanup();
  await Workmanager().initialize(backgroundSync);
  await Workmanager().cancelAll();
  try {
    await appAppearance.load();
    await dictationLanguage.load();
  } catch (_) {
    /* Keep the safe default. */
  }
  runApp(const ReadingApp());
}

class ReadingApp extends StatelessWidget {
  final WorkspaceRepository? repository;
  const ReadingApp({super.key, this.repository});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appAppearance,
    builder: (context, mode, _) => MaterialApp(
      title: 'Reading Workspace',
      debugShowCheckedModeBanner: false,
      theme: workspaceTheme(Brightness.light),
      darkTheme: workspaceTheme(Brightness.dark),
      themeMode: mode,
      home: Workspace(repository: repository),
    ),
  );
}

class Workspace extends StatefulWidget {
  final WorkspaceRepository? repository;
  const Workspace({super.key, this.repository});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> with WidgetsBindingObserver {
  final api = WorkspaceApi();
  WorkspaceRepository? repo;
  Map<String, dynamic>? user;
  bool loading = true, busy = false;
  String filter = 'all';
  String? error;
  int tab = 0;
  List<Map<String, dynamic>> docs = [],
      notes = [],
      collections = [],
      searchResults = [];
  StreamSubscription<List<SharedMediaFile>>? sharing;
  Timer? timer;
  final shareInbox = ShareInbox(
    read: () => secure.read(key: 'pending_share_queue'),
    write: (value) => secure.write(key: 'pending_share_queue', value: value),
  );
  late final Future<void> initialShares;
  bool workspaceReady = false;
  int shareGeneration = 0;
  bool savingShares = false;
  bool addExpanded = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sharing = ReceiveSharingIntent.instance.getMediaStream().listen(
      receive,
      onError: (e) => mounted
          ? setState(() => error = 'Could not receive the shared link.')
          : null,
    );
    initialShares = ReceiveSharingIntent.instance
        .getInitialMedia()
        .then((files) async {
          if (await receive(files)) {
            await ReceiveSharingIntent.instance.reset();
          }
        })
        .catchError((Object e) {
          if (mounted) {
            setState(() => error = 'Could not receive initial share: $e');
          }
        });
    restore();
  }

  @override
  void dispose() {
    timer?.cancel();
    sharing?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    api.client.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && repo != null) sync();
  }

  Future<void> restore() async {
    try {
      await shareInbox.load();
    } catch (e) {
      if (mounted) setState(() => error = 'Could not read pending shares: $e');
    }
    final legacyShare = await secure.read(key: 'pending_share');
    if (legacyShare != null) {
      await shareInbox.add(legacyShare);
      await secure.delete(key: 'pending_share');
    }
    final identity = await secure.read(key: 'user');
    // Retain the previous workspace identity only to locate its local database.
    api.token = null;
    user = identity == null ? null : jsonDecode(identity);
    final databasePath = await secure.read(key: 'active_database');
    repo =
        widget.repository ??
        WorkspaceRepository(
          api,
          await LocalStore.open(
            databasePath == null && user != null ? user!['id'] : 0,
            databasePath: databasePath,
          ),
          content: localContent(),
        );
    await repo!.restoreMode();
    await refresh();
    await initialShares;
    workspaceReady = true;
    final restorationGeneration = shareGeneration;
    final incomingShare = shareInbox.pending.isNotEmpty;
    if (incomingShare) await saveShared();
    if (!mounted) return;
    setState(() => loading = false);
    // Recover persisted captures after a process interruption, without a backend.
    for (final doc in docs.where(
      (d) =>
          d['type'] == 'web_article' &&
          ['queued', 'processing'].contains(d['extraction_status']),
    )) {
      unawaited(prepareCaptured(doc));
    }
    if (!incomingShare) {
      final active = await repo!.store.activeReader();
      if (active != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              shareInbox.pending.isEmpty &&
              restorationGeneration == shareGeneration) {
            unawaited(openDoc(active));
          }
        });
        WidgetsBinding.instance.scheduleFrame();
      }
    }
  }

  Future<bool> receive(List<SharedMediaFile> files) async {
    try {
      for (final file in files) {
        final url =
            ShareInbox.urlFromText(file.path) ??
            ShareInbox.urlFromText(file.message ?? '');
        if (url != null) {
          shareGeneration++;
          await shareInbox.add(url);
        }
      }
      if (workspaceReady && mounted) await saveShared();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = 'Could not retain shared link: $e');
      return false;
    }
  }

  Future<void> prepareCaptured(Map<String, dynamic> doc) async {
    final repository = repo!;
    if (doc['extraction_status'] == 'ready') return;
    try {
      await repository.prepareArticle(doc['id']);
      if (mounted && identical(repo, repository)) {
        await refresh();
        unawaited(sync());
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not prepare article: $e');
    }
  }

  Future<void> saveShared() async {
    if (savingShares || repo == null) return;
    savingShares = true;
    try {
      await act(() async {
        while (shareInbox.pending.isNotEmpty) {
          final url = shareInbox.pending.first;
          final doc = await repo!.capture(
            url,
            extract: false,
            reuseExisting: true,
          );
          await shareInbox.acknowledge(url);
          await refresh();
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
            setState(() => tab = 0);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  doc['extraction_status'] == 'ready'
                      ? 'Link is in your library.'
                      : 'Link saved. Preparing article…',
                ),
              ),
            );
          }
          unawaited(prepareCaptured(doc));
        }
      });
    } finally {
      savingShares = false;
    }
  }

  LocalContent localContent() => LocalContent(
    pdfText: (bytes) async {
      await pdfrxFlutterInitialize();
      final pdf = await PdfDocument.openData(bytes);
      final passages = <Map<String, dynamic>>[];
      try {
        for (final page in pdf.pages) {
          final text = await page.loadText();
          passages.add({
            'id': 'page${page.pageNumber}',
            'type': 'p',
            'page': page.pageNumber,
            'text': text?.fullText ?? '',
          });
        }
      } finally {
        await pdf.dispose();
      }
      return passages;
    },
  );
  Future<void> refresh() async {
    if (repo == null) return;
    final d = await repo!.store.all('documents'),
        n = await repo!.store.all('notes'),
        c = await repo!.store.all('collections');
    d.sort(
      (a, b) => (b['captured_at'] as String? ?? '').compareTo(
        a['captured_at'] as String? ?? '',
      ),
    );
    if (mounted) {
      setState(() {
        docs = d;
        notes = n;
        collections = c;
      });
    }
  }

  Future<void> sync() async {
    if (repo == null) return;
    await repo!.sync();
    await refresh();
    if (mounted) setState(() => error = repo!.syncError);
  }

  Future<void> act(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addLink() async {
    await showDialog(
      context: context,
      builder: (_) => CaptureDialog(
        collections: collections,
        onSave: (url, tags, ids) async {
          final saved = await repo!.capture(
            url,
            extract: false,
            tags: tags,
            collectionIds: ids,
          );
          await refresh();
          if (mounted) setState(() => tab = 0);
          unawaited(prepareCaptured(saved));
        },
      ),
    );
  }

  Future<void> importFile() async {
    final result = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'epub', 'txt'],
    );
    final path = result?.path;
    if (path == null) return;
    await act(() async {
      await repo!.importLocal(
        await File(path).readAsBytes(),
        path.split(Platform.pathSeparator).last,
      );
      await refresh();
    });
  }

  Future<void> openDoc(Map<String, dynamic> doc) async {
    final repository = repo!;
    try {
      await repository.store.setActiveReader(doc['id']);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save active reader: $e');
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SourceReader(document: doc, repo: repository),
      ),
    );
    if (!mounted || !identical(repo, repository)) return;
    await repository.store.setMeta('active_reader', null);
    await refresh();
    unawaited(sync());
  }

  Future<void> noteEditor(Map<String, dynamic> note) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            WorkspaceNoteEditor(repo: repo!, note: note, onOpenSource: openDoc),
      ),
    );
    await refresh();
    unawaited(sync());
  }

  Future<void> createCollection() async {
    final repository = repo!;
    await showDialog<void>(
      context: context,
      builder: (_) => CreateCollectionDialog(
        onCreate: (name) async {
          await repository.createCollection(name);
          if (!mounted || !identical(repo, repository)) return;
          await act(() async {
            await refresh();
            unawaited(sync());
          });
        },
      ),
    );
  }

  Widget documentList(List<Map<String, dynamic>> values) => values.isEmpty
      ? const Padding(
          padding: EdgeInsets.all(35),
          child: Text('Save a link or import a PDF to start reading.'),
        )
      : Column(
          children: values
              .map(
                (d) => ListTile(
                  leading: Icon(
                    d['type'] == 'pdf'
                        ? Icons.picture_as_pdf
                        : Icons.article_outlined,
                  ),
                  title: Text(
                    d['title'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    (d['extraction_status'] == 'ready'
                            ? '${d['reading_status']}'
                            : '${d['extraction_status']}')
                        .replaceAll('_', ' '),
                  ),
                  onTap: () => openDoc(d),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'export') {
                        await exportDocument(context, repo!, d);
                      }
                      if (v == 'delete') {
                        if (!mounted) return;
                        if (!await confirmDeleteDocument(
                              context,
                              source: true,
                            ) ||
                            !mounted) {
                          return;
                        }
                        await act(() async {
                          await repo!.deleteDocument(d);
                          await refresh();
                          unawaited(sync());
                        });
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'export',
                        child: Text('Export document'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete file and notes'),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final labels = ['Home', 'Documents', 'Search', 'Collections', 'Library'];
    return PopScope(
      canPop: !addExpanded,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && addExpanded) setState(() => addExpanded = false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(labels[tab]),
          actions: [
            IconButton(
              onPressed: busy ? null : importFile,
              icon: const Icon(Icons.upload_file),
              tooltip: 'Import PDF, EPUB or text',
            ),
            IconButton(
              onPressed: settings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: sync,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('$error\nSaved edits remain in your outbox.'),
                  ),
                ),
              if (tab == 0)
                WorkspaceHome(
                  documents: docs,
                  notes: notes,
                  documentList: documentList,
                  onOpen: openDoc,
                  onNote: noteEditor,
                  onLibrary: () => setState(() {
                    filter = 'all';
                    tab = 4;
                  }),
                  onDocuments: () => setState(() => tab = 1),
                  onAddLink: addLink,
                  onImport: importFile,
                  busy: busy,
                ),
              if (tab == 1) ...[
                FilledButton(
                  onPressed: () => act(() async {
                    await repo!.createDraft();
                    await refresh();
                  }),
                  child: const Text('Create empty document'),
                ),
                Text('Drafts', style: Theme.of(context).textTheme.titleLarge),
                ...notes
                    .where((n) => n['metadata_json']?['kind'] == 'draft')
                    .map(
                      (n) => ListTile(
                        title: Text(n['title'] ?? 'Untitled document'),
                        onTap: () => noteEditor(n),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'export') {
                              await exportDocument(context, repo!, n);
                            }
                            if (value == 'delete') {
                              if (!mounted) return;
                              if (!await confirmDeleteDocument(this.context) ||
                                  !mounted) {
                                return;
                              }
                              await act(() async {
                                await repo!.deleteNote(n);
                                await refresh();
                                unawaited(sync());
                              });
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'export',
                              child: Text('Export document'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete document'),
                            ),
                          ],
                        ),
                      ),
                    ),
                Text(
                  'Source notebooks',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text('Select a passage in a source to add a note.'),
                for (final doc in docs.where(
                  (d) => notes.any((n) => n['document_id'] == d['id']),
                ))
                  ExpansionTile(
                    title: Text("${doc['title']} — notes"),
                    children: [
                      for (final n in notes.where(
                        (n) => n['document_id'] == doc['id'],
                      ))
                        SourceNotebookEntry(
                          note: n,
                          onOpen: () => openDoc({
                            ...doc,
                            'open_passage_id':
                                n['metadata_json']?['source_reference']?['locator_json']?['passage_id'],
                          }),
                          onDelete: () async {
                            if (!await confirmDeleteNote(context) || !mounted) {
                              return;
                            }
                            await act(() async {
                              await repo!.deleteNote(n);
                              await refresh();
                              unawaited(sync());
                            });
                          },
                          onEdit: () => noteEditor(n),
                          onAdd: () => chooseDraft(
                            context,
                            repo!,
                            n,
                          ).then((_) => refresh()),
                        ),
                    ],
                  ),
                ...notes
                    .where(
                      (n) =>
                          n['document_id'] == null &&
                          n['metadata_json']?['kind'] != 'draft',
                    )
                    .map(
                      (n) => ListTile(
                        title: NoteBody(n['body']),
                        subtitle: const Text('Existing note'),
                        onTap: () => noteEditor(n),
                      ),
                    ),
              ],
              if (tab == 2) ...[
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search downloaded sources and notes',
                  ),
                  onChanged: (q) async {
                    final result = await repo!.store.search(q);
                    if (mounted) setState(() => searchResults = result);
                  },
                ),
                ...searchResults.map(
                  (r) => ListTile(
                    title: Text(
                      r['title'] ??
                          r['body'] ??
                          r['selected_text'] ??
                          r['name'] ??
                          '',
                    ),
                    subtitle: Text(r['entity']),
                    onTap: () {
                      final id = r['entity'] == 'documents'
                          ? r['id']
                          : r['document_id'];
                      final found = docs.where((d) => d['id'] == id);
                      if (found.isNotEmpty) openDoc(found.first);
                    },
                  ),
                ),
              ],
              if (tab == 4) ...[
                Text(
                  'All saved sources',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                DropdownButton<String>(
                  value: filter,
                  items: ['all', 'unread', 'reading', 'completed']
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setState(() => filter = v!),
                ),
                documentList(
                  docs
                      .where(
                        (d) => filter == 'all' || d['reading_status'] == filter,
                      )
                      .toList(),
                ),
                const Divider(),
              ],
              if (tab == 3 || tab == 4) ...[
                Row(
                  children: [
                    Text(
                      'Collections',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: createCollection,
                      child: const Text('New'),
                    ),
                  ],
                ),
                ...collections.map(
                  (c) => ExpansionTile(
                    title: Text(c['name']),
                    children: [
                      documentList(
                        docs
                            .where(
                              (d) => (d['collections'] as List? ?? []).any(
                                (x) => x['id'] == c['id'],
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (addExpanded) ...[
              FloatingActionButton.extended(
                heroTag: 'upload-document',
                onPressed: busy
                    ? null
                    : () {
                        setState(() => addExpanded = false);
                        importFile();
                      },
                icon: const Icon(Icons.upload_file),
                label: const Text('Upload Document'),
              ),
              const SizedBox(height: 12),
              FloatingActionButton.extended(
                heroTag: 'save-link',
                onPressed: busy
                    ? null
                    : () {
                        setState(() => addExpanded = false);
                        addLink();
                      },
                icon: const Icon(Icons.link),
                label: const Text('Save Link'),
              ),
              const SizedBox(height: 12),
            ],
            FloatingActionButton(
              tooltip: addExpanded
                  ? 'Close add actions'
                  : 'Add document or link',
              onPressed: busy
                  ? null
                  : () => setState(() => addExpanded = !addExpanded),
              child: Icon(addExpanded ? Icons.close : Icons.add),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() {
            tab = v;
            addExpanded = false;
          }),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_document),
              label: 'Documents',
            ),
            NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              label: 'Collections',
            ),
            NavigationDestination(
              icon: Icon(Icons.library_books_outlined),
              label: 'Library',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> exportBackup() => act(() async {
    final bytes = await repo!.store.exportArchive(
      preferences: {
        'app_theme': appAppearance.value == ThemeMode.dark ? 'dark' : 'light',
        'audio_language': dictationLanguage.value,
      },
      pendingShares: shareInbox.pending,
    );
    await saveDocumentExport(
      fileName: 'reading-workspace.zip',
      format: 'zip',
      bytes: bytes,
    );
  });

  Future<void> importBackup() => act(() async {
    final result = await FilePicker.pickFile(
      dialogTitle: 'Import local backup',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result == null) return;
    final selectedPath = result.path;
    if (selectedPath == null) {
      throw StateError('The selected backup is unavailable.');
    }
    final file = File(selectedPath);
    if (await file.length() > LocalBackup.maxBytes) {
      throw const FormatException('Backup must be at most 256 MiB.');
    }
    final bytes = await file.readAsBytes();
    final backup = LocalBackup.decode(bytes);
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Open this backup?'),
        content: const Text(
          'The backup opens as a separate local workspace with its files, notes '
          'and settings. Your current workspace is kept. You can open it again '
          'from Settings → Open a previous local workspace.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    final path =
        '${await getDatabasesPath()}/reading_import_${const Uuid().v4()}.db';
    final destination = await LocalStore.open(0, databasePath: path);
    try {
      await backup.restore(destination);
      for (final entry in backup.preferences.entries) {
        await destination.setMeta(
          'backup_preference:${entry.key}',
          entry.value,
        );
      }
      await activateWorkspace(destination);
      for (final url in backup.pendingShares) {
        await shareInbox.add(url);
      }
    } catch (_) {
      // A failed import never changes the active workspace or its original files.
      if (repo!.store != destination) {
        await destination.db.close();
        await deleteDatabase(path);
      }
      rethrow;
    }
  });

  Future<void> activateWorkspace(LocalStore destination) async {
    await NativeSpeech.stopAll();
    final previous = repo!.store;
    await previous.setMeta(
      'backup_preference:app_theme',
      appAppearance.value == ThemeMode.dark ? 'dark' : 'light',
    );
    await previous.setMeta(
      'backup_preference:audio_language',
      dictationLanguage.value,
    );
    final history = List<String>.from(
      jsonDecode(await secure.read(key: 'local_workspace_history') ?? '[]'),
    );
    for (final path in [previous.db.path, destination.db.path]) {
      if (!history.contains(path)) history.add(path);
    }
    await secure.write(
      key: 'local_workspace_history',
      value: jsonEncode(history),
    );
    final next = WorkspaceRepository(api, destination, content: localContent());
    await next.restoreMode();
    await secure.write(key: 'active_database', value: destination.db.path);
    repo = next;
    try {
      final theme = await destination.meta('backup_preference:app_theme');
      final language = await destination.meta(
        'backup_preference:audio_language',
      );
      if (theme != null &&
          (appAppearance.value == ThemeMode.dark) != (theme == 'dark')) {
        await appAppearance.toggle();
      }
      if (language != null) await dictationLanguage.choose(language);
    } finally {
      searchResults = [];
      filter = 'all';
      await refresh();
    }
    // Retain the old connection while any existing article extraction completes.
  }

  Future<void> previousWorkspaces() => act(() async {
    final paths = List<String>.from(
      jsonDecode(await secure.read(key: 'local_workspace_history') ?? '[]'),
    ).where((path) => path != repo!.store.db.path).toList();
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Previous local workspaces'),
        children: [
          if (paths.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No previous workspaces.'),
            ),
          for (var i = 0; i < paths.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, paths[i]),
              child: Text('Local workspace ${i + 1}'),
            ),
        ],
      ),
    );
    if (selected != null) {
      if (!await File(selected).exists()) {
        throw StateError('This local workspace is no longer available.');
      }
      await activateWorkspace(await LocalStore.open(0, databasePath: selected));
    }
  });

  Future<void> settings() async {
    try {
      await dictationLanguage.load();
    } catch (_) {
      /* Use the current local language. */
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: appAppearance,
                  builder: (context, mode, _) => SwitchListTile(
                    title: const Text('Dark theme'),
                    secondary: const Icon(Icons.dark_mode_outlined),
                    value: mode == ThemeMode.dark,
                    onChanged: (_) async {
                      try {
                        await appAppearance.toggle();
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Could not save theme: $e')),
                          );
                        }
                      }
                    },
                  ),
                ),
                DictationLanguageSetting(preferences: dictationLanguage),
                ReaderAppearancePanel(store: repo!.store),
                ReadingPreferencesPanel(store: repo!.store),
                const Divider(height: 32),
                Text('Local data', style: Theme.of(ctx).textTheme.titleLarge),
                const Text(
                  'Your reading, files and notes are stored on this device.',
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          exportBackup();
                        },
                  child: const Text('Export all local data'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          importBackup();
                        },
                  child: const Text('Import local backup'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          previousWorkspaces();
                        },
                  child: const Text('Open a previous local workspace'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SourceReader extends StatefulWidget {
  final Map<String, dynamic> document;
  final WorkspaceRepository repo;
  final SpeechTransport? speechTransport;
  const SourceReader({
    super.key,
    required this.document,
    required this.repo,
    this.speechTransport,
  });
  @override
  State<SourceReader> createState() => _SourceReaderState();
}

class _SourceReaderState extends State<SourceReader>
    with WidgetsBindingObserver {
  late Map<String, dynamic> doc;
  List<Map<String, dynamic>> notes = [], highlights = [];
  final readerKey = GlobalKey<ScaffoldState>();
  final itemScroll = ItemScrollController();
  final scrollOffset = ScrollOffsetController();
  final viewportKey = GlobalKey();
  late final ReadingCheckpoint checkpoint;
  bool positionReady = false;
  bool listening = false;
  var speechPlayerKey = GlobalKey<SpeechPlayerState>();
  bool noteActionsExpanded = false, capturingVoiceNote = false;
  Widget? voiceCapture;
  String? listeningPassage;
  int? listeningOffset;
  SpeechChunk? spokenChunk;
  String readerMode = 'scroll';
  bool get pageMode => readerMode == 'pages';
  bool get speedMode => readerMode == 'speed';
  bool get guidedMode => readerMode == 'guided';
  int guidedWpm = 300;
  bool guidedLines = false;
  final guidedKey = GlobalKey<GuidedReaderState>();
  void pauseVisualReading() {
    speedKey.currentState?.pause();
    guidedKey.currentState?.pause();
  }

  int speedWpm = 300;
  final speedKey = GlobalKey<SpeedReaderState>();
  double readingFraction = 0;
  final pagedKey = GlobalKey<PagedReaderState>();
  final searchTargetKey = GlobalKey();
  ReaderOccurrence? searchTarget;
  final itemPositions = ItemPositionsListener.create();
  final currentPassage = ValueNotifier<String?>(null);
  String? get activePassage => currentPassage.value;
  set activePassage(String? value) => currentPassage.value = value;
  List<Map<String, dynamic>> passages = [];
  Map<String, int> passageIndices = {};
  ReadingPreferences readingPreferences = const ReadingPreferences();
  RepeatedPageMargins? pageMargins;
  final noteText = TextEditingController();
  final noteBuffers = <String, String>{};
  String bufferKey() => editingNote != null
      ? "edit:${editingNote!['id']}"
      : "new:${noteLocator?['passage_id']}:${noteLocator?['start']}:${noteLocator?['end']}";
  void keepBuffer() {
    final key = bufferKey();
    if (noteText.text != (editingNote?['body'] ?? '')) {
      noteBuffers[key] = noteText.text;
    } else {
      noteBuffers.remove(key);
    }
  }

  String? noteQuote, editorError;
  Map<String, dynamic>? noteLocator, editingNote, selectedLocator;
  String? selectedQuote;
  bool noteSaving = false;
  ReaderAppearance readerAppearance = const ReaderAppearance();
  double get size => readerAppearance.size;
  bool get appDark => appAppearance.value == ThemeMode.dark;
  bool get dark => readerAppearance.isDark(appDark);
  bool busy = false;
  String? error;
  Uint8List? pdf;
  void noteBodyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    doc = widget.document;
    WidgetsBinding.instance.addObserver(this);
    checkpoint = ReadingCheckpoint(
      widget.repo.store,
      doc['id'],
      onError: (e) {
        if (mounted) {
          setState(() => error = 'Could not save reading position: $e');
        }
      },
    );
    updatePassages();
    itemPositions.itemPositions.addListener(trackPassage);
    noteText.addListener(noteBodyChanged);
    load(restorePosition: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    checkpoint.dispose();
    itemPositions.itemPositions.removeListener(trackPassage);
    currentPassage.dispose();
    noteText.removeListener(noteBodyChanged);
    noteText.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(checkpoint.flush());
  }

  Future<void> load({bool restorePosition = false}) async {
    if (restorePosition) {
      final appearance = await ReaderAppearance.load(widget.repo.store);
      final mode = await widget.repo.store.meta('reader_mode');
      final savedSpeed = int.tryParse(
        await widget.repo.store.meta('reader_speed_wpm') ?? '',
      );
      final savedGuidedSpeed = int.tryParse(
        await widget.repo.store.meta('reader_guided_wpm') ?? '',
      );
      final savedGuidedLines =
          await widget.repo.store.meta('reader_guided_unit') == 'lines';
      final preferences = await ReadingPreferences.load(widget.repo.store);
      if (mounted) {
        setState(() {
          readerAppearance = appearance;
          readerMode = ['pages', 'speed', 'guided'].contains(mode)
              ? mode!
              : 'scroll';
          speedWpm = (savedSpeed ?? 300).clamp(100, 1000);
          guidedWpm = (savedGuidedSpeed ?? 300).clamp(100, 1000);
          guidedLines = savedGuidedLines;
          searchTarget = null;
          if (readingPreferences.hideHeaders != preferences.hideHeaders ||
              readingPreferences.hideFooters != preferences.hideFooters) {
            speechPlayerKey = GlobalKey<SpeechPlayerState>();
          }
          readingPreferences = preferences;
        });
      }
    }
    if (doc['type'] == 'web_article' &&
        ['queued', 'processing'].contains(doc['extraction_status'])) {
      await widget.repo.prepareArticle(doc['id']);
    }
    final fresh = await widget.repo.store.get('documents', doc['id']);
    final n = await widget.repo.store.all('notes'),
        h = await widget.repo.store.all('highlights');
    if (mounted) {
      setState(() {
        doc = fresh ?? doc;
        updatePassages();
        activePassage ??= (doc['passages'] as List?)?.firstOrNull?['id'];
        notes = n.where((n) => n['document_id'] == doc['id']).toList();
        highlights = h
            .where(
              (h) =>
                  h['document_id'] == doc['id'] &&
                  h['metadata_json']?['removed'] != true,
            )
            .toList();
      });
    }
    if (doc['type'] == 'pdf') {
      try {
        final bytes = await widget.repo.download(doc['id']);
        if (mounted) setState(() => pdf = bytes);
      } catch (e) {
        if (mounted) setState(() => error = e.toString());
      }
    }
    if (restorePosition) {
      final saved = await widget.repo.store.readerPosition(doc['id']);
      final progress = await widget.repo.store.get(
        'reading_progress',
        doc['id'],
      );
      final explicit = widget.document['open_passage_id'];
      final savedPassage = saved?['passage_id'];
      final fallback = progress?['position_data_json']?['passage_id'];
      final target = [
        explicit,
        savedPassage,
        fallback,
      ].whereType<String>().where(passageIndices.containsKey).firstOrNull;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (target != null) {
          readingFraction = explicit == null && target == savedPassage
              ? (saved?['fraction'] as num? ?? 0).toDouble()
              : 0;
          jump(target, fraction: readingFraction);
          // First lay out the target, then restore its relative vertical offset.
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          final fraction = explicit == null && target == savedPassage
              ? (saved?['fraction'] as num? ?? 0).toDouble()
              : 0.0;
          final position = itemPositions.itemPositions.value
              .where((p) => p.index == passageIndices[target]! + 1)
              .firstOrNull;
          final box = viewportKey.currentContext?.findRenderObject();
          if (!pageMode &&
              !speedMode &&
              !guidedMode &&
              fraction > 0 &&
              position != null &&
              box is RenderBox &&
              box.hasSize) {
            await scrollOffset.animateScroll(
              offset:
                  fraction *
                  (position.itemTrailingEdge - position.itemLeadingEdge) *
                  box.size.height,
              duration: const Duration(milliseconds: 1),
            );
          }
        }
        if (!mounted) return;
        positionReady = true;
        trackPassage();
      });
      // Ensure restoration runs even when all asynchronous reads finish after layout.
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  Future<void> act(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      await load();
      unawaited(widget.repo.sync());
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void updatePassages() {
    passages = (doc['passages'] as List? ?? [])
        .map((p) => Map<String, dynamic>.from(p))
        .toList();
    passageIndices = {
      for (var i = 0; i < passages.length; i++) passages[i]['id'] as String: i,
    };
    if (!passageIndices.containsKey(activePassage)) {
      activePassage = passages.firstOrNull?['id'];
    }
    pageMargins =
        readingPreferences.hideHeaders || readingPreferences.hideFooters
        ? RepeatedPageMargins.detect(passages)
        : null;
  }

  void jump(String id, {double fraction = 0}) {
    final index = passageIndices[id];
    if (index == null) return;
    if (guidedMode) {
      selectedQuote = null;
      selectedLocator = null;
      activePassage = id;
      readingFraction = fraction;
      guidedKey.currentState?.jumpToPassage(id, fraction: fraction);
      return;
    }
    if (speedMode) {
      selectedQuote = null;
      selectedLocator = null;
      activePassage = id;
      readingFraction = fraction;
      speedKey.currentState?.jumpToPassage(id, fraction: fraction);
      return;
    }
    if (pageMode) {
      selectedQuote = null;
      selectedLocator = null;
      activePassage = id;
      pagedKey.currentState?.jumpToPassage(id, fraction: fraction);
      return;
    }
    if (!itemScroll.isAttached) return;
    selectedQuote = null;
    selectedLocator = null;
    // An indexed jump can reach unbuilt, variable-height passages directly.
    itemScroll.jumpTo(index: index + 1);
    activePassage = id;
  }

  void trackPassage() {
    if (!mounted || pageMode || speedMode || guidedMode) return;
    int? first;
    for (final position in itemPositions.itemPositions.value) {
      if (position.index < 1 ||
          position.index > passages.length ||
          position.itemTrailingEdge <= 0 ||
          position.itemLeadingEdge >= 1) {
        continue;
      }
      if (first == null || position.index < first) first = position.index;
    }
    if (first != null) {
      activePassage = passages[first - 1]['id'];
      if (positionReady) {
        final position = itemPositions.itemPositions.value.firstWhere(
          (p) => p.index == first,
        );
        final height = position.itemTrailingEdge - position.itemLeadingEdge;
        final fraction = height > 0
            ? (-position.itemLeadingEdge / height).clamp(0.0, 1.0)
            : 0.0;
        readingFraction = fraction;
        checkpoint.update(activePassage!, fraction);
      }
    }
  }

  List<Map<String, dynamic>> get positionNotes {
    final current = activePassage;
    final fallback = <String>{?current};
    final visibleIds = {
      for (final position in itemPositions.itemPositions.value)
        if (position.index >= 1 &&
            position.index <= passages.length &&
            position.itemTrailingEdge > 0 &&
            position.itemLeadingEdge < 1)
          passages[position.index - 1]['id'] as String,
    };
    final ids = pageMode
        ? pagedKey.currentState?.visiblePassageIds ?? fallback
        : speedMode || guidedMode
        ? fallback
        : {...fallback, ...visibleIds};
    return notes
        .where(
          (n) => ids.contains(
            n['metadata_json']?['source_reference']?['locator_json']?['passage_id'],
          ),
        )
        .toList();
  }

  Future<void> speakNote({String? quote, Map<String, dynamic>? locator}) async {
    pauseVisualReading();
    if (capturingVoiceNote) return;
    setState(() {
      noteActionsExpanded = false;
      capturingVoiceNote = true;
    });
    try {
      final repository = widget.repo;
      repository.editable();
      final documentId = doc['id'] as int;
      final sourceHash = doc['content_hash'];
      final pageRange = pageMode
          ? pagedKey.currentState?.visibleSelection
          : null;
      final passage =
          passages.where((p) => p['id'] == activePassage).firstOrNull ??
          passages.firstOrNull;
      final exactQuote =
          quote ??
          selectedQuote ??
          pageRange?.quote ??
          (passage == null
              ? null
              : String.fromCharCodes(
                  (passage['text'] as String).runes.take(20000),
                ));
      final exactLocator = Map<String, dynamic>.from(
        locator ??
            selectedLocator ??
            (pageRange != null
                ? {
                    'passage_id': pageRange.passageId,
                    'start': pageRange.start,
                    'end': pageRange.end,
                  }
                : {
                    'passage_id': passage?['id'],
                    'start': 0,
                    'end': exactQuote?.runes.length ?? 0,
                  }),
      );
      if (exactQuote == null ||
          exactQuote.isEmpty ||
          exactLocator['passage_id'] == null) {
        return;
      }
      Map<String, dynamic>? saved;
      if (!mounted) return;
      final capture = Completer<String?>();
      setState(() {
        voiceCapture = DictationDialog(
          key: UniqueKey(),
          transport: widget.speechTransport ?? NativeSpeech.instance,
          inlineCapture: true,
          onCaptured: (text) {
            if (!capture.isCompleted) capture.complete(text);
          },
        );
      });
      final captured = await capture.future;
      if (!mounted) return;
      setState(() {
        voiceCapture = null;
      });
      if (captured == null || captured.isEmpty) return;
      final result = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DictationDialog(
          transport: widget.speechTransport ?? NativeSpeech.instance,
          speechOnly: true,
          reviewOnly: true,
          initialText: captured,
          onSave: (transcript) async {
            if (saved != null) return;
            repository.editable();
            final current = await repository.store.get('documents', documentId);
            if (!mounted ||
                !identical(widget.repo, repository) ||
                current == null ||
                current['content_hash'] != sourceHash) {
              throw StateError(
                'Source or workspace changed; transcription is retained.',
              );
            }
            saved = await repository.createNote(
              voiceNoteBody(transcript),
              documentId: documentId,
              sourceReference: {
                'title': doc['title'],
                'original_url': doc['original_url'],
                'content_hash': sourceHash,
                'quoted_text': exactQuote,
                'locator_json': exactLocator,
              },
            );
          },
        ),
      );
      if (!mounted || result == null || saved == null) return;
      try {
        await load();
      } catch (_) {
        if (mounted) {
          setState(() {
            error = SpeechCopy().text('saved_note');
          });
        }
      }
      unawaited(repository.sync());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(SpeechCopy().text('saved_note'))),
        );
      }
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = '${SpeechCopy().text('voice_note_failed')} $failure';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          capturingVoiceNote = false;
          voiceCapture = null;
        });
      }
    }
  }

  void openNotes() {
    pauseVisualReading();
    noteActionsExpanded = false;
    keepBuffer();
    editingNote = null;
    noteQuote = null;
    noteLocator = null;
    final passages = doc['passages'] as List? ?? [];
    final p =
        passages.where((p) => p['id'] == activePassage).firstOrNull ??
        passages.firstOrNull;
    final pageRange = pageMode ? pagedKey.currentState?.visibleSelection : null;
    if (p != null) {
      noteQuote =
          selectedQuote ??
          pageRange?.quote ??
          String.fromCharCodes((p['text'] as String).runes.take(20000));
      noteLocator =
          selectedLocator ??
          (pageRange == null
              ? {
                  'passage_id': p['id'],
                  'start': 0,
                  'end': noteQuote!.runes.length,
                }
              : {
                  'passage_id': pageRange.passageId,
                  'start': pageRange.start,
                  'end': pageRange.end,
                });
    }
    noteText.text = noteBuffers[bufferKey()] ?? '';
    editorError = null;
    setState(() {});
    readerKey.currentState?.openEndDrawer();
  }

  Future<bool> mayReplaceNote() async {
    if (noteText.text == (editingNote?['body'] ?? '')) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Discard unsaved note changes?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep writing'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> editSourceNote(Map<String, dynamic> n) async {
    pauseVisualReading();
    keepBuffer();
    setState(() {
      editingNote = n;
      noteText.text = noteBuffers[bufferKey()] ?? n['body'];
      editorError = null;
    });
    readerKey.currentState?.openEndDrawer();
  }

  Future<void> deleteSourceNote(Map<String, dynamic> note) async {
    if (noteSaving || !await confirmDeleteNote(context) || !mounted) return;
    setState(() {
      noteSaving = true;
      editorError = null;
    });
    try {
      await widget.repo.deleteNote(note);
      noteBuffers.remove("edit:${note['id']}");
      if (!mounted) return;
      if (editingNote?['id'] == note['id']) {
        editingNote = null;
        noteText.clear();
        noteQuote = null;
        noteLocator = null;
        selectedQuote = null;
        selectedLocator = null;
        openNotes();
      }
      await load();
      unawaited(widget.repo.sync());
    } catch (e) {
      if (mounted) setState(() => editorError = 'Could not delete note: $e');
    } finally {
      if (mounted) setState(() => noteSaving = false);
    }
  }

  Future<Map<String, dynamic>?> saveSourceNote() async {
    if (noteText.text.trim().isEmpty) return null;
    if (editingNote != null && noteText.text == editingNote!['body']) {
      return editingNote;
    }
    setState(() {
      noteSaving = true;
      editorError = null;
    });
    try {
      Map<String, dynamic> saved;
      if (editingNote != null) {
        await widget.repo.updateNote(editingNote!, noteText.text);
        saved = (await widget.repo.store.get('notes', editingNote!['id']))!;
      } else {
        saved = await widget.repo.createNote(
          noteText.text,
          documentId: doc['id'],
          sourceReference: {
            'title': doc['title'],
            'original_url': doc['original_url'],
            'content_hash': doc['content_hash'],
            'quoted_text': noteQuote,
            'locator_json': noteLocator,
          },
        );
      }
      if (!mounted) return saved;
      noteBuffers.remove(bufferKey());
      setState(() => editingNote = saved);
      await load();
      return saved;
    } catch (e) {
      if (mounted) setState(() => editorError = '$e');
      return null;
    } finally {
      if (mounted) setState(() => noteSaving = false);
    }
  }

  Widget noteDrawer() => Theme(
    data: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Theme.of(context).colorScheme.primary,
        brightness: dark ? Brightness.dark : Brightness.light,
        surface: dark ? const Color(0xff253229) : const Color(0xfffaf8f1),
      ),
    ),
    child: Builder(
      builder: (context) => ValueListenableBuilder<String?>(
        valueListenable: currentPassage,
        builder: (context, value, child) {
          final nearby = positionNotes;
          return Drawer(
            width: MediaQuery.sizeOf(context).width.clamp(0, 440).toDouble(),
            backgroundColor: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'All source notes',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Close editor',
                                onPressed: noteSaving
                                    ? null
                                    : () => readerKey.currentState
                                          ?.closeEndDrawer(),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                          Text(
                            'At the current reading position',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (nearby.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text('No notes at this position.'),
                            )
                          else
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight:
                                    MediaQuery.sizeOf(context).height * .22,
                              ),
                              child: ListView.builder(
                                shrinkWrap: true,
                                itemCount: nearby.length,
                                itemBuilder: (context, index) {
                                  final n = nearby[index];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    selected: editingNote?['id'] == n['id'],
                                    title: Text(
                                      noteSummary(n['body']),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: IconButton(
                                      tooltip: 'Delete note',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: noteSaving
                                          ? null
                                          : () => deleteSourceNote(n),
                                    ),
                                    onTap: noteSaving
                                        ? null
                                        : () => editSourceNote(n),
                                  );
                                },
                              ),
                            ),
                          const Divider(),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  editingNote == null
                                      ? 'New note'
                                      : 'Editing note',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              if (editingNote != null ||
                                  noteText.text.isNotEmpty)
                                TextButton(
                                  onPressed: noteSaving
                                      ? null
                                      : () async {
                                          if (!await mayReplaceNote() ||
                                              !mounted) {
                                            return;
                                          }
                                          noteBuffers.remove(bufferKey());
                                          editingNote = null;
                                          noteText.clear();
                                          editorError = null;
                                          openNotes();
                                        },
                                  child: const Text('New note here'),
                                ),
                            ],
                          ),
                          if (editingNote != null)
                            NoteReferenceButton(
                              reference: Map<String, dynamic>.from(
                                editingNote!['metadata_json']?['source_reference'] ??
                                    {},
                              ),
                              onOpenSource: () {
                                readerKey.currentState?.closeEndDrawer();
                                final locator =
                                    editingNote?['metadata_json']?['source_reference']?['locator_json'];
                                if (locator?['passage_id'] != null) {
                                  jump(locator['passage_id']);
                                }
                              },
                            ),
                          if (editorError != null)
                            Text(
                              editorError!,
                              semanticsLabel: 'Note save error: $editorError',
                            ),
                          NoteTextEditor(
                            controller: noteText,
                            beforeDictation: () async => widget.repo.editable(),
                            label: 'Source note',
                            enabled: !noteSaving,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed:
                                  noteSaving ||
                                      noteText.text.trim().isEmpty ||
                                      (editingNote == null &&
                                          noteLocator == null)
                                  ? null
                                  : saveSourceNote,
                              child: Text(
                                noteSaving
                                    ? 'Saving…'
                                    : editingNote == null
                                    ? 'Save note'
                                    : 'Update note',
                              ),
                            ),
                          ),
                          if (editingNote != null)
                            IconButton(
                              tooltip: 'Delete note',
                              color: Theme.of(context).colorScheme.error,
                              onPressed: noteSaving
                                  ? null
                                  : () => deleteSourceNote(editingNote!),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  noteSaving || noteText.text.trim().isEmpty
                                  ? null
                                  : () async {
                                      final saved = await saveSourceNote();
                                      if (saved != null && context.mounted) {
                                        await chooseDraft(
                                          context,
                                          widget.repo,
                                          saved,
                                        );
                                      }
                                    },
                              child: const Text('Add to document'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  ReaderText passageDisplay(Map<String, dynamic> p) => ReaderText(
    p['text'] as String,
    pdf: doc['type'] == 'pdf',
    omitted:
        pageMargins?.omitted(
          p['id'] as String,
          hideHeaders: readingPreferences.hideHeaders,
          hideFooters: readingPreferences.hideFooters,
        ) ??
        const [],
  );

  TextStyle readerPassageStyle(Map<String, dynamic> p) {
    final heading = RegExp(r'^h[1-6]$').hasMatch('${p['type']}');
    final level = heading ? int.parse(p['type'].substring(1)) : 1;
    return TextStyle(
      fontFamily: readerAppearance.font.family,
      fontSize:
          size *
          (heading ? const [1.65, 1.4, 1.2, 1.05, 1.05, 1.05][level - 1] : 1),
      fontWeight: heading ? FontWeight.w700 : FontWeight.w400,
      fontStyle: p['type'] == 'blockquote'
          ? FontStyle.italic
          : FontStyle.normal,
      height: heading ? 1.3 : 1.75,
      color: readerAppearance.text(appDark),
    );
  }

  Widget passageText(
    Map<String, dynamic> p,
    ReaderText display, {
    int start = 0,
    int? end,
    SourceTextRange? focusRange,
  }) {
    end ??= display.text.length;
    final id = p['id'] as String;
    final isHeading = RegExp(r'^h[1-6]$').hasMatch('${p['type']}');
    final annotations = <ReaderAnnotation>[];
    void addRange(Map? locator, {Map<String, dynamic>? note}) {
      if (locator?['passage_id'] != id ||
          locator?['start'] is! int ||
          locator?['end'] is! int) {
        return;
      }
      final range = display.displayRange(locator!['start'], locator['end']);
      if (range == null) return;
      final from = (range.start - start).clamp(0, end! - start);
      final to = (range.end - start).clamp(0, end - start);
      if (to > from) annotations.add(ReaderAnnotation(from, to, note: note));
    }

    final spoken = spokenChunk;
    if (spoken != null &&
        spoken.passageId == id &&
        spoken.display.source == p['text']) {
      addRange({
        'passage_id': id,
        'start': spoken.source.start,
        'end': spoken.source.end,
      });
    }
    for (final h in highlights) {
      addRange(h['locator_json']);
    }
    for (final n in notes) {
      addRange(
        n['metadata_json']?['source_reference']?['locator_json'],
        note: n,
      );
    }
    final selectable = SelectableText(
      display.text.substring(start, end),
      onSelectionChanged: (selection, cause) {
        if (guidedMode && cause != null) pauseVisualReading();
        if (!selection.isValid || selection.isCollapsed) {
          selectedQuote = null;
          selectedLocator = null;
          return;
        }
        final range = display.selection(
          start + selection.start,
          start + selection.end,
        );
        if (range == null) return;
        selectedQuote = range.quote;
        selectedLocator = {
          'passage_id': id,
          'start': range.start,
          'end': range.end,
        };
      },
      style: readerPassageStyle(p),
      contextMenuBuilder: (context, state) {
        final buttons = state.contextMenuButtonItems;
        final selection = state.textEditingValue.selection;
        final range = display.selection(
          start + selection.start,
          start + selection.end,
        );
        final startOffset = range?.start ?? -1;
        final endOffset = range?.end ?? -1;
        final alreadyHighlighted = highlights.any(
          (h) =>
              h['locator_json']['passage_id'] == id &&
              h['locator_json']['start'] == startOffset &&
              h['locator_json']['end'] == endOffset,
        );

        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: state.contextMenuAnchors,
          buttonItems: [
            ...buttons,
            ContextMenuButtonItem(
              label: SpeechCopy().text('listen'),
              onPressed: () {
                if (range == null) return;
                ContextMenuController.removeAny();
                setState(() {
                  listening = true;
                  listeningPassage = id;
                  listeningOffset = range.start;
                  spokenChunk = null;
                });
              },
            ),
            ContextMenuButtonItem(
              label: SpeechCopy().text('speak_note'),
              onPressed: () {
                if (range == null) return;
                ContextMenuController.removeAny();
                speakNote(
                  quote: range.quote,
                  locator: {
                    'passage_id': id,
                    'start': range.start,
                    'end': range.end,
                    'content_hash': doc['content_hash'],
                  },
                );
              },
            ),
            ContextMenuButtonItem(
              label: 'Add note',
              onPressed: () {
                final selection = state.textEditingValue.selection;
                if (selection.isCollapsed) return;
                final range = display.selection(
                  start + selection.start,
                  start + selection.end,
                );
                if (range == null) return;
                ContextMenuController.removeAny();
                passageNote(range.quote, {
                  'passage_id': id,
                  'start': range.start,
                  'end': range.end,
                  'content_hash': doc['content_hash'],
                });
              },
            ),
            ContextMenuButtonItem(
              label: alreadyHighlighted ? 'Remove highlight' : 'Highlight',
              onPressed: () {
                final selection = state.textEditingValue.selection;
                if (selection.isCollapsed) return;
                final range = display.selection(
                  start + selection.start,
                  start + selection.end,
                );
                if (range == null) return;
                ContextMenuController.removeAny();
                act(
                  () => widget.repo.highlight(doc['id'], range.quote, {
                    'passage_id': id,
                    'start': range.start,
                    'end': range.end,
                    'content_hash': doc['content_hash'],
                  }),
                );
              },
            ),
          ],
        );
      },
    );
    final match = searchTarget;
    final from = match == null
        ? 0
        : (match.start - start).clamp(0, end - start);
    final to = match == null ? 0 : (match.end - start).clamp(0, end - start);
    final selected = match?.passageId == id && to > from;
    return Semantics(
      key: selected && !pageMode ? searchTargetKey : null,
      header: isHeading,
      child: ReaderAnnotations(
        selectable: selectable,
        annotations: annotations,
        searchRange: selected ? (start: from, end: to) : null,
        focusRange: focusRange,
        onOpenNote: editSourceNote,
      ),
    );
  }

  Future<void> findInText() async {
    pauseVisualReading();
    final result = await showModalBottomSheet<ReaderOccurrence>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: ReaderSearchSheet(
          displays: {
            for (final p in passages) p['id'] as String: passageDisplay(p),
          },
        ),
      ),
    );
    if (!mounted || result == null) return;
    final p = passages[passageIndices[result.passageId]!];
    final display = passageDisplay(p);
    setState(() => searchTarget = result);
    jump(result.passageId, fraction: result.start / display.text.length);
    if (pageMode || speedMode || guidedMode) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final targetContext = searchTargetKey.currentContext;
    if (targetContext == null || !targetContext.mounted) return;
    final box = targetContext.findRenderObject();
    final viewport = viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox || viewport is! RenderBox) return;
    final painter = TextPainter(
      text: TextSpan(
        text: display.text,
        style: DefaultTextStyle.of(targetContext).style
            .merge(readerPassageStyle(p)),
      ),
      textDirection: Directionality.of(targetContext),
      textScaler: MediaQuery.textScalerOf(targetContext),
    )..layout(maxWidth: box.size.width - ReaderAnnotations.gutter);
    final boxes = painter.getBoxesForSelection(
      TextSelection(baseOffset: result.start, extentOffset: result.end),
    );
    final top = boxes.isEmpty ? 0.0 : boxes.first.top;
    final offset =
        box.localToGlobal(Offset(0, top)).dy -
        viewport.localToGlobal(Offset.zero).dy -
        24;
    painter.dispose();
    await scrollOffset.animateScroll(
      offset: offset,
      duration: const Duration(milliseconds: 1),
    );
  }

  Future<void> readingSettings() async {
    pauseVisualReading();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tune),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Reader settings',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close reader settings',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: appAppearance,
                    builder: (context, mode, _) => SwitchListTile(
                      title: const Text('Dark theme'),
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: mode == ThemeMode.dark,
                      onChanged: (_) async {
                        try {
                          await appAppearance.toggle();
                        } catch (e) {
                          if (mounted) {
                            setState(() => error = 'Could not save theme: $e');
                          }
                        }
                      },
                    ),
                  ),
                  const ListTile(
                    leading: Icon(Icons.chrome_reader_mode_outlined),
                    title: Text('Reading mode'),
                  ),
                  SwitchListTile(
                    title: const Text('Vertical scrolling'),
                    secondary: const Icon(Icons.swap_vert),
                    value: readerMode == 'scroll',
                    onChanged: (v) async {
                      if (!v) return;
                      Navigator.pop(context);
                      await changeReadingMode('scroll');
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Page turning'),
                    secondary: const Icon(Icons.auto_stories_outlined),
                    value: pageMode,
                    onChanged: (v) async {
                      Navigator.pop(context);
                      await changeReadingMode(v ? 'pages' : 'scroll');
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Speed reading'),
                    secondary: const Icon(Icons.speed),
                    subtitle: const Text(
                      'One word at a time · adjustable speed',
                    ),
                    value: speedMode,
                    onChanged: (v) async {
                      Navigator.pop(context);
                      await changeReadingMode(v ? 'speed' : 'scroll');
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Guided reading'),
                    secondary: const Icon(Icons.highlight_alt),
                    subtitle: const Text(
                      'Follow highlighted sentences or lines',
                    ),
                    value: guidedMode,
                    onChanged: (v) async {
                      Navigator.pop(context);
                      await changeReadingMode(v ? 'guided' : 'scroll');
                    },
                  ),
                  ReaderAppearancePanel(
                    store: widget.repo.store,
                    onChanged: (value) => setState(() {
                      selectedQuote = null;
                      selectedLocator = null;
                      readerAppearance = value;
                    }),
                  ),
                  ListTile(
                    title: const Text('Find in text'),
                    leading: const Icon(Icons.search),
                    onTap: passages.isEmpty
                        ? null
                        : () {
                            Navigator.pop(context);
                            findInText();
                          },
                  ),
                  ListTile(
                    title: const Text('Collections and tags'),
                    leading: const Icon(Icons.folder_outlined),
                    onTap: () {
                      Navigator.pop(context);
                      organize();
                    },
                  ),
                  ListTile(
                    title: const Text('Audio settings'),
                    leading: const Icon(Icons.settings_voice),
                    onTap: () async {
                      Navigator.pop(context);
                      if (!listening) {
                        setState(() {
                          listening = true;
                          listeningPassage = activePassage;
                          listeningOffset = null;
                        });
                      }
                      await WidgetsBinding.instance.endOfFrame;
                      if (mounted) {
                        await speechPlayerKey.currentState?.openSettings();
                      }
                    },
                  ),
                  ReadingPreferencesPanel(store: widget.repo.store),
                  ListTile(
                    title: const Text('Delete file and notes'),
                    leading: const Icon(Icons.delete_outline),
                    onTap: () async {
                      Navigator.pop(context);
                      if (!await confirmDeleteDocument(
                            this.context,
                            source: true,
                          ) ||
                          !mounted) {
                        return;
                      }
                      try {
                        await widget.repo.deleteDocument(doc);
                        if (mounted) Navigator.pop(this.context);
                      } catch (e) {
                        if (mounted) {
                          setState(() => error = 'Could not delete source: $e');
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    try {
      final appearance = await ReaderAppearance.load(widget.repo.store);
      final preferences = await ReadingPreferences.load(widget.repo.store);
      if (!mounted) return;
      selectedQuote = null;
      selectedLocator = null;
      setState(() {
        readerAppearance = appearance;
        searchTarget = null;
        if (readingPreferences.hideHeaders != preferences.hideHeaders ||
            readingPreferences.hideFooters != preferences.hideFooters) {
          speechPlayerKey = GlobalKey<SpeechPlayerState>();
        }
        readingPreferences = preferences;
        spokenChunk = null;
        pageMargins = preferences.hideHeaders || preferences.hideFooters
            ? RepeatedPageMargins.detect(passages)
            : null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not load reading settings: $e');
      }
    }
  }

  Future<void> changeReadingMode(String mode) async {
    if (readerMode == mode) return;
    pauseVisualReading();
    final target = activePassage;
    final fraction = readingFraction;
    selectedQuote = null;
    selectedLocator = null;
    final wasReady = positionReady;
    positionReady = false;
    setState(() {
      readerMode = mode;
      if (mode == 'speed' || mode == 'guided') {
        listening = false;
        spokenChunk = null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (target != null) {
        jump(target, fraction: fraction);
        if (mode == 'scroll' && fraction > 0) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          final position = itemPositions.itemPositions.value
              .where((p) => p.index == passageIndices[target]! + 1)
              .firstOrNull;
          final box = viewportKey.currentContext?.findRenderObject();
          if (position != null && box is RenderBox && box.hasSize) {
            await scrollOffset.animateScroll(
              offset:
                  fraction *
                  (position.itemTrailingEdge - position.itemLeadingEdge) *
                  box.size.height,
              duration: const Duration(milliseconds: 1),
            );
          }
        }
      }
      if (!mounted) return;
      positionReady = wasReady;
      if (mode == 'scroll') trackPassage();
    });
    try {
      await widget.repo.store.setMeta('reader_mode', mode);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save reading mode: $e');
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appAppearance,
    builder: (context, mode, _) => Theme(
      data: workspaceTheme(
        readerAppearance.isDark(mode == ThemeMode.dark)
            ? Brightness.dark
            : Brightness.light,
      ),
      child: Builder(builder: buildReader),
    ),
  );

  Widget buildReader(BuildContext context) {
    final notedPassages = notes
        .map(
          (n) =>
              n['metadata_json']?['source_reference']?['locator_json']?['passage_id'],
        )
        .toSet();
    final checkpoints = [
      for (var i = 0; i < passages.length; i++)
        if (notedPassages.contains(passages[i]['id'])) i,
    ];
    return Scaffold(
      key: readerKey,
      endDrawer: noteDrawer(),
      endDrawerEnableOpenDragGesture: !pageMode,
      onEndDrawerChanged: (open) {
        if (open) pauseVisualReading();
        if (!open) unawaited(widget.repo.sync());
      },
      floatingActionButton: PopScope(
        canPop: !noteActionsExpanded,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && noteActionsExpanded) {
            setState(() {
              noteActionsExpanded = false;
            });
          }
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (noteActionsExpanded) ...[
              FloatingActionButton.extended(
                heroTag: 'reader-text-note',
                icon: const Icon(Icons.edit_note),
                label: Text(SpeechCopy().text('text_note')),
                onPressed: capturingVoiceNote ? null : openNotes,
              ),
              const SizedBox(height: 12),
              FloatingActionButton.extended(
                heroTag: 'reader-speak-note',
                icon: const Icon(Icons.mic_none),
                label: Text(SpeechCopy().text('speak_note')),
                onPressed: capturingVoiceNote ? null : speakNote,
              ),
              const SizedBox(height: 12),
            ],
            ValueListenableBuilder<String?>(
              valueListenable: currentPassage,
              builder: (context, value, child) => FloatingActionButton(
                heroTag: 'reader-note-actions',
                tooltip: noteActionsExpanded
                    ? SpeechCopy().text('close_note_actions')
                    : positionNotes.isEmpty
                    ? 'Add note here'
                    : 'Notes here (${positionNotes.length}) or add note',
                onPressed: passages.isEmpty || capturingVoiceNote
                    ? null
                    : () {
                        pauseVisualReading();
                        setState(() {
                          noteActionsExpanded = !noteActionsExpanded;
                        });
                      },
                child: Icon(
                  noteActionsExpanded ? Icons.close : Icons.edit_note,
                ),
              ),
            ),
          ],
        ),
      ),
      bottomSheet: voiceCapture,
      bottomNavigationBar: listening
          ? SpeechPlayer(
              key: speechPlayerKey,
              repo: widget.repo,
              transport: widget.speechTransport,
              document: doc,
              passages: passages,
              display: passageDisplay,
              startPassage: listeningPassage,
              startOffset: listeningOffset,
              currentPassage: () => activePassage,
              onClose: () => setState(() {
                listening = false;
                spokenChunk = null;
              }),
              onFollow: (id) {
                if (activePassage != id) jump(id);
              },
              onSpoken: (chunk) {
                if (mounted && spokenChunk != chunk) {
                  setState(() {
                    spokenChunk = chunk;
                  });
                }
              },
            )
          : passages.isEmpty
          ? null
          : ValueListenableBuilder<String?>(
              valueListenable: currentPassage,
              builder: (context, value, child) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: 12,
                    right: 80,
                    bottom: 4,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Slider(
                        label: 'Reading position',
                        min: 0,
                        max: (passages.length - 1)
                            .clamp(1, double.infinity)
                            .toDouble(),
                        value: (passageIndices[activePassage] ?? 0).toDouble(),
                        onChanged: passages.length < 2
                            ? null
                            : (v) {
                                jump(passages[v.round()]['id']);
                              },
                      ),
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final i in checkpoints)
                              TextButton(
                                onPressed: () {
                                  jump(passages[i]['id']);
                                },
                                child: Text(
                                  '● ${i + 1}',
                                  semanticsLabel: 'Notes at passage ${i + 1}',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      backgroundColor: readerAppearance.surface(appDark),
      appBar: AppBar(
        title: Text(doc['title'], maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Export document',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () {
              pauseVisualReading();
              exportDocument(context, widget.repo, doc);
            },
          ),
          IconButton(
            tooltip: SpeechCopy().text('listen'),
            icon: const Icon(Icons.headphones_outlined),
            onPressed: () {
              pauseVisualReading();
              setState(() {
                listening = !listening;
                spokenChunk = null;
                listeningPassage =
                    selectedLocator?['passage_id'] ?? activePassage;
                listeningOffset = selectedLocator?['start'];
              });
            },
          ),
          IconButton(
            onPressed: readingSettings,
            tooltip: 'Reading settings',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: guidedMode
          ? Column(
              children: [
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                Expanded(
                  child: GuidedReader(
                    key: guidedKey,
                    passages: passages,
                    display: passageDisplay,
                    style: readerPassageStyle,
                    textBuilder: (p, display, range) =>
                        passageText(p, display, focusRange: range),
                    displayRevision: Object.hash(
                      readingPreferences.hideHeaders,
                      readingPreferences.hideFooters,
                    ),
                    initialPassage: activePassage,
                    initialFraction: readingFraction,
                    wordsPerMinute: guidedWpm,
                    lines: guidedLines,
                    onPlay: () {
                      if (listening) {
                        setState(() {
                          listening = false;
                          spokenChunk = null;
                        });
                      }
                    },
                    onPosition: (id, fraction) {
                      activePassage = id;
                      readingFraction = fraction;
                      if (positionReady) checkpoint.update(id, fraction);
                    },
                    onSpeed: (value) async {
                      setState(() => guidedWpm = value);
                      try {
                        await widget.repo.store.setMeta(
                          'reader_guided_wpm',
                          '$value',
                        );
                      } catch (e) {
                        if (mounted) {
                          setState(
                            () => error =
                                'Could not save guided reading speed: $e',
                          );
                        }
                      }
                    },
                    onLines: (value) async {
                      setState(() => guidedLines = value);
                      try {
                        await widget.repo.store.setMeta(
                          'reader_guided_unit',
                          value ? 'lines' : 'sentences',
                        );
                      } catch (e) {
                        if (mounted) {
                          setState(
                            () => error =
                                'Could not save guided reading mode: $e',
                          );
                        }
                      }
                    },
                  ),
                ),
              ],
            )
          : speedMode
          ? Column(
              children: [
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                Expanded(
                  child: SpeedReader(
                    key: speedKey,
                    passages: passages,
                    display: passageDisplay,
                    displayRevision: Object.hash(
                      readingPreferences.hideHeaders,
                      readingPreferences.hideFooters,
                    ),
                    initialPassage: activePassage,
                    initialFraction: readingFraction,
                    textSize: size,
                    fontFamily: readerAppearance.font.family,
                    textColor: readerAppearance.text(appDark),
                    wordsPerMinute: speedWpm,
                    onPosition: (id, fraction) {
                      activePassage = id;
                      readingFraction = fraction;
                      if (positionReady) checkpoint.update(id, fraction);
                    },
                    onSpeed: (value) async {
                      setState(() => speedWpm = value);
                      try {
                        await widget.repo.store.setMeta(
                          'reader_speed_wpm',
                          '$value',
                        );
                      } catch (e) {
                        if (mounted) {
                          setState(
                            () => error = 'Could not save reading speed: $e',
                          );
                        }
                      }
                    },
                  ),
                ),
              ],
            )
          : pageMode && passages.isNotEmpty
          ? Column(
              children: [
                ValueListenableBuilder<String?>(
                  valueListenable: currentPassage,
                  builder: (context, id, _) {
                    final p = passages.where((p) => p['id'] == id).firstOrNull;
                    if (p == null || !PassageMedia.available(p)) {
                      return const SizedBox.shrink();
                    }
                    return TextButton.icon(
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Images and links'),
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (context) => SafeArea(
                          child: SizedBox(
                            height: MediaQuery.sizeOf(context).height * .7,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: PassageMedia(p),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                Expanded(
                  child: PagedReader(
                    textRightInset: ReaderAnnotations.gutter,
                    key: pagedKey,
                    passages: passages,
                    displayRevision: Object.hash(
                      readingPreferences.hideHeaders,
                      readingPreferences.hideFooters,
                    ),
                    display: passageDisplay,
                    style: readerPassageStyle,
                    fragmentBuilder: (p, display, start, end) =>
                        passageText(p, display, start: start, end: end),
                    initialPassage: activePassage,
                    initialFraction: readingFraction,
                    onPosition: (id, fraction) {
                      selectedQuote = null;
                      selectedLocator = null;
                      activePassage = id;
                      readingFraction = fraction;
                      if (positionReady) checkpoint.update(id, fraction);
                    },
                  ),
                ),
              ],
            )
          : Center(
              child: ConstrainedBox(
                key: viewportKey,
                constraints: const BoxConstraints(maxWidth: 850),
                child: ScrollablePositionedList.builder(
                  itemScrollController: itemScroll,
                  scrollOffsetController: scrollOffset,
                  itemPositionsListener: itemPositions,
                  itemCount: passages.length + 2,
                  padding: EdgeInsets.symmetric(
                    horizontal: MediaQuery.sizeOf(context).width < 600
                        ? 20
                        : 40,
                    vertical: 32,
                  ),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (doc['author'] != null || doc['publisher'] != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                [doc['publisher'], doc['author']]
                                    .where(
                                      (v) =>
                                          v != null && v.toString().isNotEmpty,
                                    )
                                    .join(' · '),
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.5,
                                  color: dark
                                      ? const Color(0xffc2cebe)
                                      : const Color(0xff56644f),
                                ),
                              ),
                            ),
                          Semantics(
                            header: true,
                            child: Text(
                              doc['title'],
                              style: TextStyle(
                                fontFamily: readerAppearance.font.family,
                                fontSize: size * 1.85,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: dark
                                    ? Colors.white
                                    : const Color(0xff354333),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (doc['original_url'] != null)
                            TextButton(
                              onPressed: () => launchUrl(
                                Uri.parse(doc['original_url']),
                                mode: LaunchMode.externalApplication,
                              ),
                              child: const Text('Open original source ↗'),
                            ),
                          if (error != null)
                            Text(
                              error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          if (busy) const LinearProgressIndicator(),
                          if ([
                            'queued',
                            'processing',
                          ].contains(doc['extraction_status']))
                            const Text(
                              'Saved. Readable content will be prepared when online.',
                            ),
                          if ([
                            'failed',
                            'unsupported',
                            'partial',
                          ].contains(doc['extraction_status']))
                            Column(
                              children: [
                                Text(
                                  'Content ${doc['extraction_status']}. ${doc['extraction_error_code'] ?? ''}',
                                ),
                                TextButton(
                                  onPressed: () => act(() async {
                                    await widget.repo.retryLocal(doc);
                                  }),
                                  child: const Text('Retry extraction'),
                                ),
                              ],
                            ),
                          if (pdf != null) ...[
                            Text(
                              'Original PDF',
                              style: TextStyle(
                                color: dark
                                    ? const Color(0xffc2cebe)
                                    : const Color(0xff56644f),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: MediaQuery.sizeOf(context).height * 0.8,
                              child: PdfViewer.data(
                                pdf!,
                                sourceName: 'source-${doc['id']}.pdf',
                              ),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.fullscreen),
                              label: const Text('Read PDF full screen'),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(title: Text(doc['title'])),
                                    body: PdfViewer.data(
                                      pdf!,
                                      sourceName: 'source-${doc['id']}.pdf',
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (doc['type'] == 'pdf' && passages.isNotEmpty) ...[
                            const SizedBox(height: 32),
                            Text(
                              'Extracted text',
                              style: TextStyle(
                                fontSize: size * 1.35,
                                fontWeight: FontWeight.w600,
                                color: dark
                                    ? Colors.white
                                    : const Color(0xff354333),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Use the original PDF above for its page layout, titles, and figures. '
                              'Extracted text supports highlights and notes; columns and formatting may differ.',
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.6,
                                color: dark
                                    ? const Color(0xffc2cebe)
                                    : const Color(0xff56644f),
                              ),
                            ),
                          ],
                        ],
                      );
                    }
                    if (index <= passages.length) {
                      final p = passages[index - 1], id = p['id'] as String;
                      final display = passageDisplay(p);
                      final isHeading = RegExp(r'^h[1-6]$')
                          .hasMatch('${p['type']}');
                      final quote = p['type'] == 'blockquote';
                      return Container(
                        key: ValueKey(id),
                        margin: EdgeInsets.only(top: isHeading ? 32 : 20),
                        padding: EdgeInsets.only(
                          left: quote || p['type'] == 'li' ? 16 : 0,
                        ),
                        decoration: quote
                            ? BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: dark
                                        ? const Color(0xffa2b295)
                                        : const Color(0xff8a9b79),
                                    width: 3,
                                  ),
                                ),
                              )
                            : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (p['page'] != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Page ${p['page']}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: dark
                                        ? const Color(0xffc2cebe)
                                        : const Color(0xff56644f),
                                  ),
                                ),
                              ),
                            passageText(p, display),
                            if (PassageMedia.available(p)) PassageMedia(p),
                            ...highlights
                                .where(
                                  (h) => h['locator_json']['passage_id'] == id,
                                )
                                .map(
                                  (h) => Container(
                                    margin: const EdgeInsets.only(top: 8),
                                    padding: const EdgeInsets.all(8),
                                    color: dark
                                        ? const Color(0xff51451d)
                                        : const Color(0xfff1e7b7),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Highlighted: ${h['selected_text']}',
                                        ),
                                        if (h['note_text'] != null)
                                          Text(h['note_text']),
                                        TextButton(
                                          onPressed: () => passageNote(
                                            h['selected_text'],
                                            Map<String, dynamic>.from(
                                              h['locator_json'],
                                            ),
                                          ),
                                          child: const Text('Add passage note'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (passages.isNotEmpty)
                          FilledButton(
                            onPressed: () => act(
                              () => widget.repo.progress(
                                doc['id'],
                                passages.last['id'],
                                1,
                              ),
                            ),
                            child: const Text('Mark complete'),
                          ),
                        const Divider(height: 45),
                        Text(
                          'Source notes',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        ...notes.map(
                          (n) => Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  NoteBody(n['body']),
                                  TextButton(
                                    onPressed: () => editSourceNote(n),
                                    child: const Text('Edit note'),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      final id =
                                          n['metadata_json']?['source_reference']?['locator_json']?['passage_id'];
                                      if (id != null) jump(id);
                                    },
                                    child: const Text('Go to passage'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        chooseDraft(context, widget.repo, n),
                                    child: const Text('Add to draft'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Text(
                          'Select text in a passage and choose Add passage note.',
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
    );
  }

  Future<void> organize() async {
    final collections = await widget.repo.store.all('collections');
    final selected = ((doc['collections'] as List?) ?? [])
        .map<int>((c) => c['id'] as int)
        .toSet();
    final tags = TextEditingController(
      text: ((doc['tags'] as List?) ?? []).map((t) => t['name']).join(', '),
    );
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Organize source'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...collections.map(
                  (c) => CheckboxListTile(
                    title: Text(c['name']),
                    value: selected.contains(c['id']),
                    onChanged: (checked) => setDialog(() {
                      if (checked == true) {
                        selected.add(c['id']);
                      } else {
                        selected.remove(c['id']);
                      }
                    }),
                  ),
                ),
                TextField(
                  controller: tags,
                  decoration: const InputDecoration(
                    labelText: 'Tags, separated by commas',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await widget.repo.organize(
                  doc,
                  selected.toList(),
                  tags.text
                      .split(',')
                      .map((t) => t.trim())
                      .where((t) => t.isNotEmpty)
                      .toList(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await load();
                unawaited(widget.repo.sync());
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    tags.dispose();
  }

  Future<void> passageNote(String quote, Map<String, dynamic> locator) async {
    if (!await mayReplaceNote() || !mounted) return;
    setState(() {
      noteQuote = quote;
      noteLocator = locator;
      editingNote = null;
      noteText.clear();
      editorError = null;
    });
    readerKey.currentState?.openEndDrawer();
  }
}
