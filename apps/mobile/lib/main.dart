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
import 'package:sqflite/sqflite.dart';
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
import 'data/repository.dart';
import 'data/local_content.dart';
import 'data/billing.dart';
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
import 'widgets/delete_note_dialog.dart';
import 'widgets/reader_search.dart';
import 'widgets/paged_reader.dart';
import 'widgets/workspace_note_editor.dart';
import 'widgets/note_reference_button.dart';
import 'widgets/source_notebook_entry.dart';
import 'widgets/document_destination_picker.dart';

const secure = FlutterSecureStorage();
@pragma('vm:entry-point')
void backgroundSync() {
  Workmanager().executeTask((task, input) async {
    final token = await secure.read(key: 'token');
    final identity = await secure.read(key: 'user');
    if (token == null || identity == null) return true;
    final user = jsonDecode(identity);
    final databasePath = await secure.read(key: 'active_database');
    final store = await LocalStore.open(
      databasePath == null && user != null ? user!['id'] : 0,
      databasePath: databasePath,
    );
    final api = WorkspaceApi()..token = token;
    final repo = WorkspaceRepository(api, store);
    await repo.restoreMode();
    if (!repo.cloudActive) {
      await store.db.close();
      api.client.close();
      return true;
    }
    try {
      await repo.sync();
      return repo.syncError == null;
    } finally {
      await store.db.close();
      api.client.close();
    }
  });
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
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (repo != null) sync();
    });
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
    final token = await secure.read(key: 'token');
    final identity = await secure.read(key: 'user');
    api.token = token;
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
    if (repo!.cloudActive) unawaited(sync());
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
  Future<void> signedIn(
    Map<String, dynamic> identity, {
    bool persist = true,
  }) async {
    await NativeSpeech.stopAll();
    user = identity;
    if (persist) await secure.write(key: 'user', value: jsonEncode(identity));
    if (identity['entitlement']?['active'] != true) {
      await subscribe(identity);
      identity = Map<String, dynamic>.from(await api.call('me'));
      user = identity;
    }
    if (persist) await secure.write(key: 'user', value: jsonEncode(identity));
    final previous = await secure.read(
      key: 'account_database_${identity['id']}',
    );
    if (previous != null && previous != repo!.store.db.path) {
      if ((await repo!.store.all('documents')).isNotEmpty ||
          (await repo!.store.all('notes')).isNotEmpty) {
        throw StateError(
          'An earlier local workspace exists for this account. Export this workspace before returning to it.',
        );
      }
      await repo!.store.db.close();
      repo = WorkspaceRepository(
        api,
        await LocalStore.open(0, databasePath: previous),
        content: localContent(),
      );
      await repo!.restoreMode();
    }
    await secure.write(
      key: 'account_database_${identity['id']}',
      value: repo!.store.db.path,
    );
    await secure.write(key: 'active_database', value: repo!.store.db.path);
    await repo!.upgrade(
      identity['id'],
      Map<String, dynamic>.from(identity['entitlement'] ?? {}),
    );
    if (Platform.isAndroid || Platform.isIOS) {
      await Workmanager().registerPeriodicTask(
        Platform.isIOS ? 'com.readingworkspace.mobile.sync' : 'reading-sync',
        'reading-sync',
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    }
    await sync();
  }

  Future<void> subscribe(Map<String, dynamic> identity) async {
    final billing = StoreBilling();
    final offers = await billing.offers(identity['id']);
    if (!mounted) return;
    final purchased = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cloud sync & AI subscription'),
        content: const Text(
          'Free local reading remains available forever. Choose a store subscription to enable cloud sync and AI. The store confirms the price, trial and renewal terms before purchase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep local mode'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await billing.restore(identity['id']);
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                      .showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: const Text('Restore purchases'),
          ),
          ...offers.map(
            (package) => TextButton(
              onPressed: () async {
                try {
                  await billing.purchase(package);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx)
                        .showSnackBar(SnackBar(content: Text(e.toString())));
                  }
                }
              },
              child: Text(
                '${package.storeProduct.title} · ${package.storeProduct.priceString}',
              ),
            ),
          ),
        ],
      ),
    );
    if (purchased != true) {
      throw StateError('Your workspace remains in free local mode.');
    }
    final access = Map<String, dynamic>.from(
      await api.call('billing/mobile/refresh', method: 'POST'),
    );
    if (access['active'] != true) {
      throw StateError(
        'The subscription is awaiting store verification. Your content remains local; retry upgrade after verification.',
      );
    }
  }

  Future<void> upgrade() async {
    api.backendEnabled = true;
    try {
      if (user != null) {
        final identity = Map<String, dynamic>.from(await api.call('me'));
        await signedIn(identity);
        return;
      }
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Login(
            api: api,
            onLogin: (identity) async {
              await signedIn(identity);
              if (mounted) Navigator.pop(context);
            },
          ),
        ),
      );
    } finally {
      api.backendEnabled = repo?.cloudActive ?? false;
      await refresh();
    }
  }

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

  Future<void> logout() async {
    await NativeSpeech.stopAll();
    try {
      if (api.backendEnabled) await api.call('auth/logout', method: 'POST');
    } catch (_) {}
    await Workmanager().cancelAll();
    await secure.delete(key: 'token');
    await secure.delete(key: 'user');
    await repo?.store.db.close();
    api.token = null;
    await secure.delete(key: 'active_database');
    api.backendEnabled = false;
    user = null;
    // Preserve the account cache and create a separate anonymous workspace.
    final freshPath =
        '${await getDatabasesPath()}/reading_local_${DateTime.now().microsecondsSinceEpoch}.db';
    repo = WorkspaceRepository(
      api,
      await LocalStore.open(0, databasePath: freshPath),
      content: localContent(),
    );
    await secure.write(key: 'active_database', value: freshPath);
    await refresh();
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
                      if (v == 'archive') {
                        await repo!.archive(d);
                        await refresh();
                        unawaited(sync());
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'archive',
                        child: Text('Archive'),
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
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => Outbox(repo: repo!)),
              ).then((_) => refresh()),
              icon: const Icon(Icons.sync_problem),
              tooltip: 'Pending operations',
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
                ReadingPreferencesPanel(store: repo!.store),
                const Divider(height: 32),
                Text(
                  repo!.cloudActive
                      ? 'Cloud subscription'
                      : 'Free · local only',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                Text(
                  repo!.cloudActive
                      ? 'Premium access ends ${repo!.entitlement?.endsAt}. Cloud recovery lasts 90 days after expiry.'
                      : 'Your reading, files and notes are stored on this device. No account is needed.',
                ),
                TextButton(
                  onPressed: () async {
                    final bytes = await repo!.store.exportArchive();
                    await FilePicker.saveFile(
                      dialogTitle: 'Export local workspace',
                      fileName: 'reading-workspace.zip',
                      bytes: bytes,
                    );
                  },
                  child: const Text('Export local data and original files'),
                ),
                if (!repo!.cloudActive)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      act(upgrade);
                    },
                    child: const Text('Upgrade / resume cloud migration'),
                  ),
                if (repo!.cloudActive) ...[
                  SwitchListTile(
                    title: const Text('Allow AI processing'),
                    subtitle: const Text(
                      'Send requested passages to the AI provider.',
                    ),
                    value: user?['ai_consent'] == true,
                    onChanged: (value) async {
                      final identity = Map<String, dynamic>.from(
                        await api.call(
                          'me',
                          method: 'PATCH',
                          body: {'ai_consent': value},
                        ),
                      );
                      user = identity;
                      await secure.write(
                        key: 'user',
                        value: jsonEncode(identity),
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        settings();
                      }
                    },
                  ),
                  TextButton(
                    onPressed: () async {
                      final access = Map<String, dynamic>.from(
                        await api.call('subscription'),
                      );
                      var url = access['manage_url'];
                      if (access['provider'] == 'stripe') {
                        url = (await api.call(
                          'billing/portal',
                          method: 'POST',
                        ))['url'];
                      }
                      if (access['provider'] == 'revenuecat') {
                        url = await StoreBilling().managementUrl(user!['id']);
                      }
                      if (url != null) {
                        await launchUrl(
                          Uri.parse(url),
                          mode: LaunchMode.externalApplication,
                        );
                      } else {
                        await api.call('subscription/cancel', method: 'POST');
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Manage / cancel renewal'),
                  ),
                ],
                if (user != null)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      act(() async {
                        await repo!.localOnly();
                        await Workmanager().cancelAll();
                      });
                    },
                    child: const Text('Use local mode'),
                  ),
                if (user != null)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      act(logout);
                    },
                    child: const Text('Sign out · keep account cache'),
                  ),
                if (user != null && repo!.cloudActive)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      deleteAccount();
                    },
                    child: const Text('Delete cloud account'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> deleteAccount() async {
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permanently delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This deletes saved sources, notes, highlights, files, and conversations.',
            ),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await act(() async {
        await api.call(
          'me',
          method: 'DELETE',
          body: {'password': password.text},
        );
        final dbPath = repo!.store.db.path;
        await logout();
        await File(dbPath).delete();
      });
    }
    password.dispose();
  }
}

class Login extends StatefulWidget {
  final WorkspaceApi api;
  final Future<void> Function(Map<String, dynamic>) onLogin;
  const Login({super.key, required this.api, required this.onLogin});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(),
      password = TextEditingController(),
      name = TextEditingController(),
      confirm = TextEditingController();
  bool register = false, busy = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.menu_book, size: 60, color: Color(0xff365e43)),
                const SizedBox(height: 25),
                Text(
                  register
                      ? 'Create your workspace'
                      : 'A home for what stays with you.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 25),
                if (register)
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                TextField(
                  controller: password,
                  obscureText: true,
                  autofillHints: [
                    register
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: register
                        ? '12+ characters, with letters and numbers'
                        : null,
                  ),
                ),
                if (register)
                  TextField(
                    controller: confirm,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Confirm password',
                    ),
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          try {
                            final response = await widget.api.call(
                              'auth/${register ? 'register' : 'login'}',
                              method: 'POST',
                              body: {
                                'email': email.text.trim(),
                                'password': password.text,
                                'client': 'mobile',
                                if (register) 'name': name.text,
                                if (register)
                                  'password_confirmation': confirm.text,
                              },
                            );
                            widget.api.token = response['token'];
                            await secure.write(
                              key: 'token',
                              value: response['token'],
                            );
                            await widget.onLogin(
                              Map<String, dynamic>.from(response['user']),
                            );
                          } catch (e) {
                            if (mounted) setState(() => error = e.toString());
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(
                    busy
                        ? 'Please wait…'
                        : register
                        ? 'Create account'
                        : 'Sign in',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => register = !register),
                  child: Text(
                    register ? 'Already have an account?' : 'Create an account',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class Outbox extends StatefulWidget {
  final WorkspaceRepository repo;
  const Outbox({super.key, required this.repo});
  @override
  State<Outbox> createState() => _OutboxState();
}

class _OutboxState extends State<Outbox> {
  List<Map<String, dynamic>> operations = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final ops = await widget.repo.store.pending();
    if (mounted) setState(() => operations = ops);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pending operations'),
      actions: [
        IconButton(
          onPressed: () async {
            await widget.repo.sync();
            await load();
          },
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Saved locally. Failed requests are retained until synchronization succeeds. Conflicting edits require your review.',
        ),
        ...operations.map(
          (op) => Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(op['type']),
                  if (op['error'] != null) Text(op['error']),
                  if (op['current'] != null) ...[
                    const Text('Your pending edit:'),
                    SelectableText(op['payload']),
                    const Text('Latest server version:'),
                    SelectableText(op['current']),
                    TextButton(
                      onPressed: () async {
                        await widget.repo.resolveConflict(op);
                        await widget.repo.sync();
                        await load();
                      },
                      child: const Text(
                        'Apply my edit over the latest version',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (operations.isEmpty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Text('Everything is synchronized.'),
          ),
      ],
    ),
  );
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
  bool noteActionsExpanded = false, capturingVoiceNote = false;
  Widget? voiceCapture;
  String? listeningPassage;
  int? listeningOffset;
  SpeechChunk? spokenChunk;
  bool pageMode = false;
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
  double size = 19;
  bool get dark => appAppearance.value == ThemeMode.dark;
  bool busy = false;
  String? error;
  final question = TextEditingController();
  Map<String, dynamic>? answer;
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
    question.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(checkpoint.flush());
  }

  Future<void> load({bool restorePosition = false}) async {
    if (restorePosition) {
      final mode = await widget.repo.store.meta('reader_mode');
      final preferences = await ReadingPreferences.load(widget.repo.store);
      if (mounted) {
        setState(() {
          pageMode = mode == 'pages';
          searchTarget = null;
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
    pageMargins =
        readingPreferences.hideHeaders || readingPreferences.hideFooters
        ? RepeatedPageMargins.detect(passages)
        : null;
  }

  void jump(String id, {double fraction = 0}) {
    final index = passageIndices[id];
    if (index == null) return;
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
    if (!mounted || pageMode) return;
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
    noteActionsExpanded = false;
    keepBuffer();
    editingNote = null;
    noteQuote = null;
    noteLocator = null;
    final passages = doc['passages'] as List? ?? [];
    final p = passages.where((p) => p['id'] == activePassage).firstOrNull;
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
    omitted:
        pageMargins?.omitted(
          p['id'] as String,
          hideHeaders: readingPreferences.hideHeaders,
          hideFooters: readingPreferences.hideFooters,
        ) ??
        const [],
    pdf: doc['type'] == 'pdf',
    reflow:
        ['pdf', 'text'].contains(doc['type']) &&
        !['pre', 'code'].contains(p['type']),
  );

  TextStyle readerPassageStyle(Map<String, dynamic> p) {
    final heading = RegExp(r'^h[1-6]$').hasMatch('${p['type']}');
    final level = heading ? int.parse(p['type'].substring(1)) : 1;
    return TextStyle(
      fontFamily: 'Georgia',
      fontSize:
          size *
          (heading ? const [1.65, 1.4, 1.2, 1.05, 1.05, 1.05][level - 1] : 1),
      fontWeight: heading ? FontWeight.w700 : FontWeight.w400,
      fontStyle: p['type'] == 'blockquote'
          ? FontStyle.italic
          : FontStyle.normal,
      height: heading ? 1.3 : 1.75,
      color: dark ? const Color(0xffe3e8dd) : const Color(0xff3d4639),
    );
  }

  Widget passageText(
    Map<String, dynamic> p,
    ReaderText display, {
    int start = 0,
    int? end,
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
        onOpenNote: editSourceNote,
      ),
    );
  }

  Future<void> findInText() async {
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
    if (pageMode) return;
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
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ReadingPreferencesPanel(store: widget.repo.store),
          ),
        ),
      ),
    );
    try {
      final preferences = await ReadingPreferences.load(widget.repo.store);
      if (!mounted) return;
      selectedQuote = null;
      selectedLocator = null;
      setState(() {
        searchTarget = null;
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

  Future<void> changeReadingMode(bool pages) async {
    if (pageMode == pages) return;
    final target = activePassage;
    final fraction = readingFraction;
    selectedQuote = null;
    selectedLocator = null;
    final wasReady = positionReady;
    positionReady = false;
    setState(() => pageMode = pages);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (target != null) {
        jump(target, fraction: fraction);
        if (!pages && fraction > 0) {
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
      if (!pages) trackPassage();
    });
    try {
      await widget.repo.store.setMeta(
        'reader_mode',
        pages ? 'pages' : 'scroll',
      );
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save reading mode: $e');
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appAppearance,
    builder: (context, mode, _) => Theme(
      data: workspaceTheme(
        mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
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
                    : () => setState(() {
                        noteActionsExpanded = !noteActionsExpanded;
                      }),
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
              key: ValueKey(
                '${doc['id']}:${doc['content_hash']}:${readingPreferences.hideHeaders}:${readingPreferences.hideFooters}:$listeningPassage:$listeningOffset',
              ),
              repo: widget.repo,
              transport: widget.speechTransport,
              document: doc,
              passages: passages,
              display: passageDisplay,
              startPassage: listeningPassage,
              startOffset: listeningOffset,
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
      backgroundColor: dark ? const Color(0xff253229) : const Color(0xfffaf8f1),
      appBar: AppBar(
        title: Text(doc['title'], maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: SpeechCopy().text('listen'),
            icon: const Icon(Icons.headphones_outlined),
            onPressed: () => setState(() {
              listening = !listening;
              spokenChunk = null;
              listeningPassage = selectedLocator?['passage_id'];
              listeningOffset = selectedLocator?['start'];
            }),
          ),
          IconButton(
            onPressed: passages.isEmpty ? null : findInText,
            tooltip: 'Find in text',
            icon: const Icon(Icons.search),
          ),
          IconButton(
            onPressed: readingSettings,
            tooltip: 'Reading settings',
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            tooltip: pageMode
                ? 'Switch to vertical scrolling'
                : 'Switch to page turning',
            isSelected: pageMode,
            onPressed: () => changeReadingMode(!pageMode),
            icon: Icon(
              pageMode ? Icons.auto_stories_outlined : Icons.view_day_outlined,
            ),
          ),
          IconButton(
            onPressed: organize,
            icon: const Icon(Icons.folder_outlined),
            tooltip: 'Collections and tags',
          ),
          IconButton(
            tooltip: 'Toggle light/dark theme',
            onPressed: () async {
              try {
                await appAppearance.toggle();
              } catch (e) {
                if (mounted) setState(() => error = 'Could not save theme: $e');
              }
            },
            icon: const Icon(Icons.contrast),
          ),
          PopupMenuButton<double>(
            onSelected: (v) => setState(() => size = v),
            itemBuilder: (_) => [16.0, 19.0, 23.0, 27.0]
                .map(
                  (v) => PopupMenuItem(
                    value: v,
                    child: Text('Text size ${v.toInt()}'),
                  ),
                )
                .toList(),
          ),
        ],
      ),
      body: pageMode && passages.isNotEmpty
          ? Column(
              children: [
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
                                fontFamily: 'Georgia',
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
                                    if (widget.repo.cloudActive &&
                                        doc['id'] > 0) {
                                      await widget.repo.api.call(
                                        'documents/${doc['id']}/retry-extraction',
                                        method: 'POST',
                                      );
                                      await widget.repo.sync();
                                    } else {
                                      await widget.repo.retryLocal(doc);
                                    }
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
                            ...highlights
                                .where(
                                  (h) => h['locator_json']['passage_id'] == id,
                                )
                                .map(
                                  (h) => Container(
                                    margin: const EdgeInsets.only(top: 8),
                                    padding: const EdgeInsets.all(8),
                                    color: const Color(0xfff1e7b7),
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
                        if (widget.repo.cloudActive) ...[
                          const Divider(height: 40),
                          Text(
                            'Ask this source',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const Text(
                            'AI sends selected passages to the configured provider. Consent is managed in Settings.',
                          ),
                          TextButton(
                            onPressed: () => ask(summary: true),
                            child: const Text('Summarize source'),
                          ),
                          TextField(
                            controller: question,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              hintText: 'Ask a question…',
                            ),
                          ),
                          FilledButton(
                            onPressed: busy ? null : ask,
                            child: const Text('Ask'),
                          ),
                          if (answer != null) ...[
                            SelectableText(answer!['message']['content']),
                            ...(answer!['message']['citations'] as List).map(
                              (c) => TextButton(
                                onPressed: () => jump(
                                  c['source_locator_json']['passage_id'],
                                ),
                                child: Text(c['quoted_text']),
                              ),
                            ),
                          ],
                        ],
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

  Future<void> ask({bool summary = false}) async {
    await act(() async {
      if (!widget.repo.cloudActive) {
        throw StateError('An active subscription is required for AI.');
      }
      if (!summary && question.text.trim().isEmpty) return;
      final response = await widget.repo.api.call(
        'ai/${summary ? 'summarize' : 'ask'}',
        method: 'POST',
        body: {
          'document_id': doc['id'],
          if (!summary) 'question': question.text,
          if (answer != null) 'conversation_id': answer!['conversation_id'],
        },
      );
      if (mounted) setState(() => answer = Map<String, dynamic>.from(response));
      question.clear();
    });
  }
}
