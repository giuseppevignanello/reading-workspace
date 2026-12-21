import 'l10n/app_language.dart';
import 'widgets/app_language_setting.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';
import 'data/reader_appearance.dart';
import 'data/highlight_color.dart';
import 'widgets/reader_appearance_panel.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:workmanager/workmanager.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data/api.dart';
import 'audio/native_speech.dart';
import 'audio/voice_pack_manager.dart';
import 'audio/audio_settings_page.dart';
import 'audio/dictation_dialog.dart';
import 'audio/voice_note.dart';
import 'audio/speech_player.dart';
import 'audio/speech_text.dart';
import 'audio/speech_copy.dart';
import 'audio/dictation_language.dart';
import 'audio/dictation_language_setting.dart';
import 'data/app_appearance.dart';
import 'data/share_inbox.dart';
import 'data/android_share_receiver.dart';
import 'data/store.dart';
import 'data/local_translation.dart';

import 'package:crypto/crypto.dart';

import 'data/local_backup.dart';
import 'data/save_document_export.dart';

import 'package:sqflite/sqflite.dart' show getDatabasesPath, deleteDatabase;
import 'package:uuid/uuid.dart';

import 'data/repository.dart';
import 'data/local_content.dart';
import 'data/reading_checkpoint.dart';
import 'data/reading_preferences.dart';
import 'widgets/reading_preferences_panel.dart';
import 'widgets/premium_link.dart';
import 'widgets/capture_dialog.dart';
import 'widgets/workspace_home.dart';
import 'widgets/workspace_style.dart';
import 'widgets/create_collection_dialog.dart';
import 'widgets/repeated_page_margins.dart';
import 'widgets/note_editor.dart';
import 'widgets/reader_text.dart';
import 'widgets/reader_annotations.dart';
import 'widgets/reader_links.dart';
import 'widgets/featured_image.dart';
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
import 'widgets/external_source.dart';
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(context, "Added to document"))));
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  NativeSpeech.enableSessionCleanup();
  await Workmanager().initialize(backgroundSync);
  await Workmanager().cancelAll();
  for (final load in [
    appLanguage.load,
    appAppearance.load,
    dictationLanguage.load,
  ]) {
    try {
      await load();
    } catch (_) {
      /* Keep this preference's safe default. */
    }
  }
  runApp(const ReadingApp());
}

class ReadingApp extends StatelessWidget {
  final WorkspaceRepository? repository;
  const ReadingApp({super.key, this.repository});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: appAppearance,
    builder: (context, mode, _) => ValueListenableBuilder<String>(
      valueListenable: appLanguage,
      builder: (context, language, _) => MaterialApp(
        locale: language == 'system' ? null : Locale(language),
        supportedLocales: AppLanguage.locales,
        localeListResolutionCallback: (locales, supported) =>
            AppLanguage.resolve(locales ?? []),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        title: 'Quolivra',
        debugShowCheckedModeBanner: false,
        theme: workspaceTheme(Brightness.light),
        darkTheme: workspaceTheme(Brightness.dark),
        themeMode: mode,
        home: Workspace(repository: repository),
      ),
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
  String searchQuery = '';
  String? error;
  int tab = 0;
  List<Map<String, dynamic>> docs = [],
      notes = [],
      collections = [],
      searchResults = [];
  StreamSubscription<List<SharedMediaFile>>? sharing;
  AndroidShareReceiver? androidSharing;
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
    Future<void> nativeShares = Future.value();
    Future<void> pluginShares = Future.value();
    if (Platform.isAndroid || Platform.isIOS) {
      androidSharing = AndroidShareReceiver(
        receiveFile: receiveOpenFile,
        receive: (text) =>
            receive([SharedMediaFile(path: text, type: SharedMediaType.text)]),
        onError: (cause) {
          if (mounted) {
            final message = errorText(context, cause);
            setState(() => error = message);
            if (workspaceReady) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
            }
          }
        },
      );
      nativeShares = androidSharing!.start();
    }
    if (!Platform.isAndroid) {
      sharing = ReceiveSharingIntent.instance.getMediaStream().listen(
        receive,
        onError: (e) => mounted
            ? setState(
                () => error = tr(context, "Could not receive the shared link."),
              )
            : null,
      );
      pluginShares = ReceiveSharingIntent.instance
          .getInitialMedia()
          .then((files) async {
            if (await receive(files)) {
              await ReceiveSharingIntent.instance.reset();
            }
          })
          .catchError((Object e) {
            if (mounted) {
              setState(
                () => error = tr(
                  context,
                  "Could not receive initial share: {v0}",
                  [errorText(context, e)],
                ),
              );
            }
          });
    }
    initialShares = Future.wait([nativeShares, pluginShares]).then((_) {});
    restore();
  }

  @override
  void dispose() {
    timer?.cancel();
    sharing?.cancel();
    androidSharing?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    api.client.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(androidSharing?.drain());
      if (repo != null) sync();
    }
  }

  Future<void> restore() async {
    try {
      await shareInbox.load();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = tr(context, "Could not read pending shares: {v0}", [
            errorText(context, e),
          ]),
        );
      }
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
    final savedPath = await secure.read(key: 'active_database');
    final databasePath = savedPath == null
        ? null
        : await LocalStore.resolveInstalledPath(savedPath);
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
    await androidSharing?.drain();
    final restorationGeneration = shareGeneration;
    final incomingShare = shareInbox.pending.isNotEmpty || openedIncomingFile;
    if (incomingShare) await saveShared();
    if (!mounted) return;
    setState(() => loading = false);
    // Recover persisted captures after a process interruption, without a backend.
    for (final doc in docs.where(
      (d) =>
          d['type'] == 'web_article' &&
          d['premium_remote_id'] == null &&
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

  bool openedIncomingFile = false;

  Future<bool> receiveOpenFile(Map<String, dynamic> receipt) async {
    if (!workspaceReady || repo == null) return false;
    final file = File(receipt['path'] as String);
    if (await file.length() > LocalContent.maxFileBytes) {
      throw const FormatException('Files must be at most 100 MiB.');
    }
    final doc = await repo!.importLocal(
      await file.readAsBytes(),
      receipt['filename'] as String,
      deliveryId: receipt['id'] as String,
    );
    shareGeneration++;
    openedIncomingFile = true;
    await refresh();
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      // Opening the reader must not delay native acknowledgement until it closes.
      unawaited(openDoc(doc));
    }
    return true;
  }

  Future<bool> receive(List<SharedMediaFile> files) async {
    try {
      var recognized = false;
      for (final file in files) {
        final url =
            ShareInbox.urlFromText(file.path) ??
            ShareInbox.urlFromText(file.message ?? '');
        if (url != null) {
          recognized = true;
          shareGeneration++;
          await shareInbox.add(url);
        }
      }
      if (files.isNotEmpty && !recognized && mounted) {
        final message = tr(
          context,
          "No web link was found in the shared content.",
        );
        setState(() => error = message);
        if (workspaceReady) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
      if (workspaceReady && mounted && shareInbox.pending.isNotEmpty) {
        await saveShared();
      }
      return true;
    } catch (e) {
      if (mounted) {
        final message = tr(context, "Could not retain shared link: {v0}", [
          errorText(context, e),
        ]);
        setState(() => error = message);
        if (workspaceReady) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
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
      if (mounted) {
        setState(
          () => error = tr(context, "Could not prepare article: {v0}", [
            errorText(context, e),
          ]),
        );
      }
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
                      ? tr(context, "Link is in your library.")
                      : tr(context, "Link saved. Preparing article…"),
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
    if (mounted && repo!.syncError != null) {
      setState(() => error = repo!.syncError);
    }
  }

  Future<void> act(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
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

  Future<void> addExternalSource() async {
    final source = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExternalSourceDialog(repo: repo!),
    );
    await refresh();
    if (source != null && mounted) await openDoc(source);
  }

  Future<void> importFile() async {
    final result = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'epub', 'mobi', 'txt'],
    );
    final path = result?.path;
    if (path == null) return;
    await act(() async {
      if (await File(path).length() > LocalContent.maxFileBytes) {
        throw const FormatException('Files must be at most 100 MiB.');
      }
      await repo!.importLocal(
        await File(path).readAsBytes(),
        path.split(Platform.pathSeparator).last,
      );
      await refresh();
    });
  }

  Future<void> openDoc(
    Map<String, dynamic> doc, {
    String? query,
    Map? locator,
  }) async {
    final repository = repo!;
    if (doc['type'] == 'external') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ExternalSourceNotebook(
            repo: repository,
            source: doc,
            onAddToDocument: (note) => chooseDraft(context, repository, note),
          ),
        ),
      );
      await refresh();
      return;
    }
    try {
      await repository.store.setActiveReader(doc['id']);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = tr(context, "Could not save active reader: {v0}", [
            errorText(context, e),
          ]),
        );
      }
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SourceReader(
          document: doc,
          repo: repository,
          initialSearch: query,
          initialSearchLocator: locator,
        ),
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
      ? Padding(
          padding: EdgeInsets.all(35),
          child: Text(
            tr(
              context,
              "Save a link or import a PDF, EPUB, MOBI or text file.",
            ),
          ),
        )
      : Column(
          children: values
              .map(
                (d) => ListTile(
                  leading: d['featured_image']?['data'] != null
                      ? SizedBox(width: 48, child: FeaturedImage(d, height: 56))
                      : Icon(
                          d['type'] == 'external'
                              ? Icons.menu_book_outlined
                              : d['type'] == 'pdf'
                              ? Icons.picture_as_pdf
                              : Icons.article_outlined,
                        ),
                  title: Text(
                    d['title'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    d['type'] == 'external'
                        ? [
                            tr(context, 'Source without a file'),
                            if ((d['author'] ?? '').toString().isNotEmpty)
                              d['author'],
                          ].join(' · ')
                        : statusLabel(
                            context,
                            '${d['extraction_status'] == 'ready' ? d['reading_status'] : d['extraction_status']}',
                          ),
                  ),
                  onTap: () => openDoc(d),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'cover') {
                        if (!mounted) return;
                        await chooseFeaturedImage(context, repo!, d['id']);
                        await refresh();
                      }
                      if (v == 'export') {
                        if (!mounted) return;
                        await showDocumentActions(context, repo!, d);
                      }
                      if (v == 'delete') {
                        if (!mounted) return;
                        if (!await confirmDeleteDocument(
                              context,
                              source: true,
                              external: d['type'] == 'external',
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
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'cover',
                        child: Text(tr(context, 'Set featured image')),
                      ),
                      PopupMenuItem(
                        value: 'export',
                        child: Text(tr(context, "Share document")),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          tr(
                            context,
                            d['type'] == 'external'
                                ? "Delete source and notes"
                                : "Delete file and notes",
                          ),
                        ),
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
    final labels = [
      tr(context, "Home"),
      tr(context, "Documents"),
      tr(context, "Search"),
      tr(context, "Collections"),
      tr(context, "Library"),
    ];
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
              onPressed: settings,
              icon: const Icon(Icons.settings_outlined),
              tooltip: tr(context, "Settings"),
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
                    child: Text(
                      tr(context, "{v0}\nSaved edits remain in your outbox.", [
                        error,
                      ]),
                    ),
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
                  onAddExternalSource: addExternalSource,
                  busy: busy,
                ),
              if (tab != 0) ...[
                WorkspaceHeader(
                  title: labels[tab],
                  icon: [
                    Icons.home_outlined,
                    Icons.edit_document,
                    Icons.search,
                    Icons.folder_outlined,
                    Icons.library_books_outlined,
                  ][tab],
                  actions: tab == 1
                      ? FilledButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  Map<String, dynamic>? document;
                                  await act(() async {
                                    final created = await repo!.createDraft(
                                      title: tr(context, 'Untitled document'),
                                    );
                                    await refresh();
                                    document = created;
                                  });
                                  if (!mounted || document == null) return;
                                  await noteEditor(document!);
                                },
                          child: Text(tr(context, "Create empty document")),
                        )
                      : null,
                ),
                if (tab == 2) const SizedBox(height: 24),
              ],
              if (tab == 1) ...[
                WorkspaceSection(title: tr(context, 'Drafts')),
                ...notes
                    .where((n) => n['metadata_json']?['kind'] == 'draft')
                    .map(
                      (n) => WorkspacePanel(
                        child: ListTile(
                          leading: const Icon(Icons.edit_document),
                          title: Text(
                            n['title'] ?? tr(context, "Untitled document"),
                          ),
                          subtitle: Text(
                            noteSummary(n['body'] ?? ''),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => noteEditor(n),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) async {
                              if (value == 'export') {
                                await showDocumentActions(context, repo!, n);
                              }
                              if (value == 'delete') {
                                if (!mounted) return;
                                if (!await confirmDeleteDocument(
                                      this.context,
                                    ) ||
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
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'export',
                                child: Text(tr(context, "Share document")),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(tr(context, "Delete document")),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                WorkspaceSection(title: tr(context, 'Source notebooks')),
                Text(
                  tr(
                    context,
                    "Open a source to take notes, with or without a file.",
                  ),
                ),
                for (final doc in docs.where(
                  (d) =>
                      d['type'] == 'external' ||
                      notes.any((n) => n['document_id'] == d['id']),
                ))
                  WorkspacePanel(
                    child: ExpansionTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(tr(context, "{v0} — notes", [doc['title']])),
                      children: [
                        if (doc['type'] == 'external')
                          TextButton.icon(
                            onPressed: () => openDoc(doc),
                            icon: const Icon(Icons.edit_note),
                            label: Text(tr(context, 'Open notebook')),
                          ),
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
                              if (!await confirmDeleteNote(context) ||
                                  !mounted) {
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
                  ),
                ...notes
                    .where(
                      (n) =>
                          n['document_id'] == null &&
                          n['metadata_json']?['kind'] != 'draft',
                    )
                    .map(
                      (n) => WorkspacePanel(
                        child: ListTile(
                          title: NoteBody(n['body']),
                          subtitle: Text(tr(context, "Existing note")),
                          onTap: () => noteEditor(n),
                        ),
                      ),
                    ),
              ],
              if (tab == 2) ...[
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: tr(
                      context,
                      "Search downloaded sources and notes",
                    ),
                  ),
                  onChanged: (q) async {
                    searchQuery = q;
                    final result = await repo!.store.search(q);
                    if (mounted && searchQuery == q) {
                      setState(() => searchResults = result);
                    }
                  },
                ),
                const SizedBox(height: 16),
                ...searchResults.map(
                  (r) => WorkspacePanel(
                    child: ListTile(
                      title: Text(
                        r['title'] ??
                            r['body'] ??
                            r['selected_text'] ??
                            r['name'] ??
                            '',
                      ),
                      subtitle: Text(statusLabel(context, r['entity'])),
                      onTap: () {
                        final id = r['entity'] == 'documents'
                            ? r['id']
                            : r['document_id'];
                        final found = docs.where((d) => d['id'] == id);
                        if (found.isNotEmpty) {
                          openDoc(
                            found.first,
                            query: searchQuery,
                            locator:
                                r['locator_json'] ??
                                r['metadata_json']?['source_reference']?['locator_json'],
                          );
                        } else if (r['entity'] == 'notes') {
                          noteEditor(r);
                        }
                      },
                    ),
                  ),
                ),
              ],
              if (tab == 4) ...[
                WorkspaceSection(title: tr(context, 'All saved sources')),
                DropdownButton<String>(
                  value: filter,
                  items: ['all', 'unread', 'reading', 'completed']
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(statusLabel(context, v)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => filter = v!),
                ),
                WorkspacePanel(
                  child: documentList(
                    docs
                        .where(
                          (d) =>
                              filter == 'all' || d['reading_status'] == filter,
                        )
                        .toList(),
                  ),
                ),
              ],
              if (tab == 3 || tab == 4) ...[
                WorkspaceSection(
                  title: tr(context, 'Collections'),
                  action: TextButton.icon(
                    onPressed: createCollection,
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(tr(context, 'New')),
                  ),
                ),
                ...collections.map(
                  (c) => WorkspacePanel(
                    child: ExpansionTile(
                      leading: const Icon(Icons.folder_outlined),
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
                heroTag: 'external-source',
                onPressed: busy
                    ? null
                    : () {
                        setState(() => addExpanded = false);
                        addExternalSource();
                      },
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(tr(context, 'Source without a file')),
              ),
              const SizedBox(height: 12),
              FloatingActionButton.extended(
                heroTag: 'upload-document',
                onPressed: busy
                    ? null
                    : () {
                        setState(() => addExpanded = false);
                        importFile();
                      },
                icon: const Icon(Icons.upload_file),
                label: Text(tr(context, "Upload Document")),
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
                label: Text(tr(context, "Save Link")),
              ),
              const SizedBox(height: 12),
            ],
            FloatingActionButton(
              tooltip: addExpanded
                  ? tr(context, "Close add actions")
                  : tr(context, "Add document or link"),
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
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              label: tr(context, "Home"),
            ),
            NavigationDestination(
              icon: Icon(Icons.edit_document),
              label: tr(context, "Documents"),
            ),
            NavigationDestination(
              icon: Icon(Icons.search),
              label: tr(context, "Search"),
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              label: tr(context, "Collections"),
            ),
            NavigationDestination(
              icon: Icon(Icons.library_books_outlined),
              label: tr(context, "Library"),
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
      dialogTitle: translate(
        appLanguage.effectiveLocale.languageCode,
        'Export all local data',
      ),
      fileName: 'quolivra.zip',
      format: 'zip',
      bytes: bytes,
    );
  });

  Future<void> importBackup() => act(() async {
    final result = await FilePicker.pickFile(
      dialogTitle: tr(context, "Import local backup"),
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (result == null || !mounted) return;
    final selectedPath = result.path;
    if (selectedPath == null) {
      throw StateError(tr(context, "The selected backup is unavailable."));
    }
    final file = File(selectedPath);
    final size = await file.length();
    if (!mounted) return;
    if (size > LocalBackup.maxBytes) {
      throw FormatException(tr(context, "Backup must be at most 256 MiB."));
    }
    final bytes = await file.readAsBytes();
    final backup = LocalBackup.decode(bytes);
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, "Open this backup?")),
        content: Text(
          tr(
            context,
            "The backup opens as a separate local workspace with its files, notes and settings. Your current workspace is kept. You can open it again from Settings → Open a previous local workspace.",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, "Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr(context, "Import")),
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
    if (repo!.syncing) {
      final message = tr(context, 'Wait for the current sync to finish.');
      await destination.db.close();
      throw StateError(message);
    }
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
    final savedPaths = List<String>.from(
      jsonDecode(await secure.read(key: 'local_workspace_history') ?? '[]'),
    );
    final paths = (await Future.wait(
      savedPaths.map(LocalStore.resolveInstalledPath),
    )).where((path) => path != repo!.store.db.path).toSet().toList();
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr(context, "Previous local workspaces")),
        children: [
          if (paths.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(tr(context, "No previous workspaces.")),
            ),
          for (var i = 0; i < paths.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, paths[i]),
              child: Text(tr(context, "Local workspace {v0}", [i + 1])),
            ),
        ],
      ),
    );
    if (selected != null) {
      final exists = await File(selected).exists();
      if (!mounted) return;
      if (!exists) {
        throw StateError(
          tr(context, "This local workspace is no longer available."),
        );
      }
      await activateWorkspace(await LocalStore.open(0, databasePath: selected));
    }
  });

  Future<void> connectPremium() async {
    final workspace = repo!;
    var email = '';
    var password = '';
    final credentials = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'Connect Premium')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  context,
                  'Sign in with your existing Premium account to sync this local workspace.',
                ),
              ),
              TextField(
                onChanged: (value) => email = value,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(labelText: tr(context, 'Email')),
              ),
              TextField(
                onChanged: (value) => password = value,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: tr(context, 'Password')),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (email, password)),
            child: Text(tr(context, 'Connect and sync')),
          ),
        ],
      ),
    );
    if (credentials == null || !mounted || workspace != repo) return;
    await act(() async {
      await workspace.connectPremium(credentials.$1, credentials.$2);
      await refresh();
    });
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
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorkspaceHeader(
                  title: tr(context, 'Settings'),
                  icon: Icons.settings_outlined,
                ),
                const SizedBox(height: 24),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: appAppearance,
                  builder: (context, mode, _) => SwitchListTile(
                    title: Text(tr(context, "Dark theme")),
                    secondary: const Icon(Icons.dark_mode_outlined),
                    value: mode == ThemeMode.dark,
                    onChanged: (_) async {
                      try {
                        await appAppearance.toggle();
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(context, "Could not save theme: {v0}", [
                                  errorText(context, e),
                                ]),
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
                const AppLanguageSetting(),
                const PremiumLink(),
                if (repo!.api.base != null)
                  if (repo!.api.token == null)
                    ListTile(
                      leading: const Icon(Icons.cloud_outlined),
                      title: Text(tr(context, 'Connect Premium')),
                      onTap: busy
                          ? null
                          : () {
                              Navigator.pop(context);
                              connectPremium();
                            },
                    )
                  else ...[
                    ListTile(
                      leading: const Icon(Icons.sync),
                      title: Text(tr(context, 'Sync now')),
                      onTap: busy || repo!.syncing
                          ? null
                          : () {
                              Navigator.pop(context);
                              act(() async {
                                await repo!.sync();
                                await refresh();
                                if (repo!.syncError case final message?) {
                                  throw StateError(message);
                                }
                              });
                            },
                    ),
                    ListTile(
                      leading: const Icon(Icons.cloud_off_outlined),
                      title: Text(tr(context, 'Disconnect Premium')),
                      onTap: busy || repo!.syncing
                          ? null
                          : () {
                              Navigator.pop(context);
                              act(() => repo!.localOnly());
                            },
                    ),
                  ],
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: Text(tr(context, 'Offline reading voices')),
                  onTap: () => showVoicePacks(context),
                ),
                ListTile(
                  leading: const Icon(Icons.settings_voice),
                  title: Text(tr(context, 'Audio settings')),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => AudioSettingsPage(repo: repo!),
                    ),
                  ),
                ),
                DictationLanguageSetting(preferences: dictationLanguage),
                ReaderAppearancePanel(store: repo!.store),
                ReadingPreferencesPanel(store: repo!.store),
                const Divider(height: 32),
                WorkspaceSection(title: tr(context, 'Local data')),
                Text(
                  tr(
                    context,
                    "Your reading, files and notes are stored on this device.",
                  ),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(context);
                          exportBackup();
                        },
                  child: Text(tr(context, "Export all local data")),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(context);
                          importBackup();
                        },
                  child: Text(tr(context, "Import local backup")),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.pop(context);
                          previousWorkspaces();
                        },
                  child: Text(tr(context, "Open a previous local workspace")),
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
  final String? initialSearch;
  final Map? initialSearchLocator;
  const SourceReader({
    super.key,
    required this.document,
    required this.repo,
    this.speechTransport,
    this.initialSearch,
    this.initialSearchLocator,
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
  final spokenPassageKey = GlobalKey();
  int audioFollowGeneration = 0;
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
  final selectionRevision = ValueNotifier<int>(0);
  final localTranslator = LocalTranslator();
  final translationViews = <String, List<TranslatedRange>>{};
  bool translationOriginal = false, translationRunning = false;
  String translationSource = 'en', translationTarget = 'it';
  String? translationStatus;
  int translationEpoch = 0;
  HighlightColor highlightColor = HighlightColor.yellow;
  Future<void> highlightWrites = Future.value();

  List<Map<String, dynamic>> overlappingHighlights(
    Map<String, dynamic> locator,
  ) => highlights.where((h) {
    final range = h['locator_json'] as Map;
    return range['passage_id'] == locator['passage_id'] &&
        range['start'] is int &&
        range['end'] is int &&
        range['start'] < locator['end'] &&
        range['end'] > locator['start'];
  }).toList();

  Future<void> queueHighlightWrite(Future<void> Function() write) {
    return highlightWrites = highlightWrites
        .then((_) async {
          await write();
          final saved = await widget.repo.store.all('highlights');
          if (!mounted) return;
          highlights = saved
              .where(
                (h) =>
                    h['document_id'] == doc['id'] &&
                    h['deleted_at'] == null &&
                    h['metadata_json']?['removed'] != true,
              )
              .toList();
          // Do not rebuild SelectableText: replacing its span resets native handles.
          selectionRevision.value++;
          if (selectedQuote == null) setState(() {});
        })
        .catchError((Object failure) {
          if (mounted) setState(() => error = errorText(context, failure));
        });
  }

  Future<void> chooseHighlightColor(Map<String, dynamic> locator) async {
    ContextMenuController.removeAny();
    final chosen = await showDialog<HighlightColor>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr(context, 'Highlight color')),
        children: [
          for (final color in HighlightColor.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, color),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Color(color.argb),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black54),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(tr(context, color.label)),
                  if (color == highlightColor) ...[
                    const Spacer(),
                    const Icon(Icons.check),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    await queueHighlightWrite(() async {
      await widget.repo.setHighlightColor(
        doc['id'],
        overlappingHighlights(locator).map((h) => h['id'] as int).toList(),
        chosen,
      );
      if (mounted) highlightColor = chosen;
    });
  }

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
          setState(
            () => error = tr(context, "Could not save reading position: {v0}", [
              e,
            ]),
          );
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
    selectionRevision.dispose();
    translationEpoch++;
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
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      translationEpoch++;
      if (translationRunning && mounted) {
        setState(() {
          translationRunning = false;
          translationStatus = tr(context, 'Translation stopped');
        });
      }
    }
  }

  Future<void> load({bool restorePosition = false}) async {
    if (restorePosition) {
      final appearance = await ReaderAppearance.load(widget.repo.store);
      final savedHighlightColor = HighlightColor.parse(
        await widget.repo.store.meta(HighlightColor.preferenceKey),
      );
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
          highlightColor = savedHighlightColor;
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
        if (mounted) setState(() => error = errorText(context, e));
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
        final query = widget.initialSearch;
        final locator = widget.initialSearchLocator;
        final displays = {
          if ((query?.trim().isNotEmpty ?? false) || locator != null)
            for (final p in passages) p['id'] as String: passageDisplay(p),
        };
        var matches = query == null
            ? <ReaderOccurrence>[]
            : findReaderOccurrences(displays, query);
        // General search is token/prefix based; prefer the literal phrase,
        // falling back to the first matching query token in the source.
        if (matches.isEmpty && query != null) {
          for (final token in RegExp(
            r'[\p{L}\p{N}]+',
            unicode: true,
          ).allMatches(query)) {
            matches = findReaderOccurrences(displays, token.group(0)!);
            if (matches.isNotEmpty) break;
          }
        }
        ReaderOccurrence? match =
            matches
                .where((m) => m.passageId == locator?['passage_id'])
                .firstOrNull ??
            matches.firstOrNull;
        if (match == null &&
            locator?['start'] is int &&
            locator?['end'] is int) {
          final id = locator!['passage_id'];
          final range = displays[id]?.displayRange(
            locator['start'],
            locator['end'],
          );
          if (range != null) {
            match = ReaderOccurrence(id, range.start, range.end, '');
          }
        }
        if (match != null) {
          await showSearchOccurrence(match);
        } else if (target != null) {
          final positionFraction = explicit != null
              ? 0
              : target == savedPassage
              ? (saved?['fraction'])
              : (progress?['position_data_json']?['fraction']);
          final fraction = positionFraction is num && positionFraction.isFinite
              ? positionFraction.toDouble().clamp(0.0, 1.0)
              : 0.0;
          readingFraction = fraction;
          jump(target, fraction: readingFraction);
          // First lay out the target, then restore its relative vertical offset.
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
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
      if (mounted) setState(() => error = errorText(context, e));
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
            final changedMessage = tr(
              context,
              'Source or workspace changed; transcription is retained.',
            );
            final current = await repository.store.get('documents', documentId);
            if (!mounted ||
                !identical(widget.repo, repository) ||
                current == null ||
                current['content_hash'] != sourceHash) {
              throw StateError(changedMessage);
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
          builder: (context) => AlertDialog(
            title: Text(tr(context, "Discard unsaved note changes?")),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr(context, "Keep writing")),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr(context, "Discard")),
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
      if (mounted) {
        setState(
          () => editorError = tr(context, "Could not delete note: {v0}", [
            errorText(context, e),
          ]),
        );
      }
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
          final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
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
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    keyboardOpen
                                        ? tr(
                                            context,
                                            editingNote == null
                                                ? "New note"
                                                : "Editing note",
                                          )
                                        : tr(context, "All source notes"),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr(context, "Close editor"),
                                  onPressed: noteSaving
                                      ? null
                                      : () => readerKey.currentState
                                            ?.closeEndDrawer(),
                                  icon: const Icon(Icons.close),
                                ),
                              ],
                            ),
                            Text(
                              doc['title'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (!keyboardOpen) ...[
                              Text(
                                tr(context, "At the current reading position"),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (nearby.isEmpty)
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: Text(
                                    tr(context, "No notes at this position."),
                                  ),
                                )
                              else
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight:
                                        MediaQuery.sizeOf(context).height * .14,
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
                                          tooltip: tr(context, "Delete note"),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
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
                            ],
                            const Divider(),
                            if (!keyboardOpen)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      editingNote == null
                                          ? tr(context, "New note")
                                          : tr(context, "Editing note"),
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
                                      child: Text(tr(context, "New note here")),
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
                                semanticsLabel: tr(
                                  context,
                                  "Note save error: {v0}",
                                  [editorError],
                                ),
                              ),
                            Expanded(
                              child: NoteTextEditor(
                                expands: true,
                                controller: noteText,
                                beforeDictation: () async =>
                                    widget.repo.editable(),
                                label: tr(context, "Source note"),
                                enabled: !noteSaving,
                              ),
                            ),
                          ],
                        ),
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
                                    ? tr(context, "Saving…")
                                    : editingNote == null
                                    ? tr(context, "Save note")
                                    : tr(context, "Update note"),
                              ),
                            ),
                          ),
                          if (editingNote != null)
                            IconButton(
                              tooltip: tr(context, "Delete note"),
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
                              child: Text(tr(context, "Add to document")),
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

  ReaderText passageDisplay(Map<String, dynamic> p, {bool forSpeech = false}) {
    final ranges = translationViews[p['id']];
    if (!translationOriginal && ranges != null) {
      return ReaderText.translated(p['text'] as String, ranges);
    }
    return ReaderText(
      p['text'] as String,
      pdf: doc['type'] == 'pdf',
      reflow: forSpeech && doc['type'] == 'pdf',
      omitted:
          pageMargins?.omitted(
            p['id'] as String,
            hideHeaders: readingPreferences.hideHeaders,
            hideFooters: readingPreferences.hideFooters,
          ) ??
          const [],
    );
  }

  Future<void> chooseTranslation() async {
    if (translationRunning) return;
    registerTranslationLicenses();
    var source = translationSource, target = translationTarget;
    final accept = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(tr(context, 'Local translation')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr(
                  context,
                  'Download Mozilla models when needed. Translation stays on this device.',
                ),
              ),
              TextButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'Quolivra',
                ),
                child: Text(tr(context, 'Open-source licenses')),
              ),
              for (final input in [true, false])
                DropdownButtonFormField<String>(
                  initialValue: input ? source : target,
                  decoration: InputDecoration(
                    labelText: tr(
                      context,
                      input ? 'Source language' : 'Target language',
                    ),
                  ),
                  items: [
                    for (final entry in translationLanguages.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) => update(() {
                    if (input) {
                      source = value!;
                    } else {
                      target = value!;
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr(context, 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr(context, 'Translate')),
            ),
          ],
        ),
      ),
    );
    if (accept != true || !mounted || source == target) return;
    await changeReadingMode('scroll');
    if (!mounted) return;
    final epoch = ++translationEpoch;
    setState(() {
      translationSource = source;
      translationTarget = target;
      translationRunning = true;
      translationOriginal = false;
      translationViews.clear();
      translationStatus = tr(context, 'Preparing translation…');
      selectedQuote = null;
      selectedLocator = null;
      listening = false;
    });
    try {
      await localTranslator.models.download(source, target, (status) {
        if (!mounted || epoch != translationEpoch) {
          throw StateError('Translation stopped');
        }
        setState(() => translationStatus = status);
      });
      final hashes = <String>[];
      for (final pair in localTranslator.models.pairs(source, target)) {
        hashes.add(jsonEncode(await localTranslator.models.installed(pair)));
      }
      final modelHash = sha256.convert(utf8.encode(hashes.join())).toString();
      final index = passageIndices[activePassage] ?? 0;
      final ordered = [...passages.skip(index), ...passages.take(index)];
      for (final passage in ordered) {
        final text = passage['text'] as String;
        final units = translationUnits(text);
        final translated = <TranslatedRange>[];
        for (var i = 0; i < units.length; i++) {
          if (!mounted || epoch != translationEpoch) return;
          final unit = units[i];
          final hash = sha256
              .convert(utf8.encode('$modelHash:$source:$target:${unit.text}'))
              .toString();
          final key = 'translation:v2:$hash';
          var output = await widget.repo.store.meta(key);
          if (output == null) {
            output = unit.text.trim().isEmpty
                ? unit.text
                : (await localTranslator.translate(
                    [unit.text],
                    source,
                    target,
                  )).single;
            if (unit.text.trim().isNotEmpty) {
              final suffix = RegExp(r'\s*$').firstMatch(unit.text)!.group(0)!;
              output = output.trim() + suffix;
            }
            await widget.repo.store.setMeta(key, output);
          }
          translated.add((text: output, start: unit.start, end: unit.end));
          if (!mounted || epoch != translationEpoch) return;
          setState(() {
            translationViews[passage['id'] as String] = [
              ...translated,
              ...units.skip(i + 1),
            ];
            translationStatus =
                '${tr(context, 'Translating…')} ${passageIndices[passage['id']]! + 1}/${passages.length} · ${i + 1}/${units.length}';
          });
        }
      }
      if (mounted && epoch == translationEpoch) {
        setState(() => translationStatus = tr(context, 'Translation complete'));
      }
    } catch (e) {
      if (mounted && epoch == translationEpoch) {
        setState(
          () => translationStatus =
              '${tr(context, 'Translation failed')}: ${e is TranslationUnavailable ? tr(context, e.message) : e}',
        );
      }
    } finally {
      if (mounted && epoch == translationEpoch) {
        setState(() => translationRunning = false);
      }
    }
  }

  Future<void> translateSelectedText(String quote) async {
    ContextMenuController.removeAny();
    final result = localTranslator.translate(
      [quote],
      translationSource,
      translationTarget,
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr(context, 'Local translation')),
        content: FutureBuilder<List<String>>(
          future: result,
          builder: (context, snapshot) => snapshot.hasError
              ? SelectableText(
                  snapshot.error is TranslationUnavailable
                      ? tr(
                          context,
                          (snapshot.error as TranslationUnavailable).message,
                        )
                      : '${snapshot.error}',
                )
              : snapshot.hasData
              ? SelectableText(snapshot.data!.single)
              : const SizedBox(
                  height: 48,
                  child: Center(child: CircularProgressIndicator()),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, 'Close')),
          ),
        ],
      ),
    );
  }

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
    void addRange(
      Map? locator, {
      Map<String, dynamic>? note,
      HighlightColor color = HighlightColor.yellow,
    }) {
      if (locator?['passage_id'] != id ||
          locator?['start'] is! int ||
          locator?['end'] is! int) {
        return;
      }
      final range = display.displayRange(locator!['start'], locator['end']);
      if (range == null) return;
      final from = (range.start - start).clamp(0, end! - start);
      final to = (range.end - start).clamp(0, end - start);
      if (to > from) {
        annotations.add(ReaderAnnotation(from, to, note: note, color: color));
      }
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
      addRange(h['locator_json'], color: HighlightColor.parse(h['color']));
    }
    for (final n in notes) {
      addRange(
        n['metadata_json']?['source_reference']?['locator_json'],
        note: n,
      );
    }
    final selectable = SelectableText(
      textAlign: readerAppearance.alignment.textAlign,
      display.text.substring(start, end),
      onSelectionChanged: (selection, cause) {
        if (guidedMode && cause != null) pauseVisualReading();
        final range = !selection.isValid || selection.isCollapsed
            ? null
            : display.selection(start + selection.start, start + selection.end);
        final wasSelected = selectedQuote != null;
        selectedQuote = range?.quote;
        selectedLocator = range == null
            ? null
            : {
                'passage_id': id,
                'start': range.start,
                'end': range.end,
                'content_hash': doc['content_hash'],
              };
        if (range == null) {
          // Paint saved colors only after the native selection has finished.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && wasSelected && selectedQuote == null) {
              setState(() {});
            }
          });
        }
        selectionRevision.value++;
      },
      style: readerPassageStyle(p),
      contextMenuBuilder: (context, state) {
        final buttons = state.contextMenuButtonItems;
        final selection = state.textEditingValue.selection;
        final range = display.selection(
          start + selection.start,
          start + selection.end,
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
            if (range != null) ...[
              ...selectionAnnotationActions(range.quote, {
                'passage_id': id,
                'start': range.start,
                'end': range.end,
                'content_hash': doc['content_hash'],
              }),
            ],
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
    return KeyedSubtree(
      key: spoken?.passageId == id && !pageMode ? spokenPassageKey : null,
      child: Semantics(
        key: selected && !pageMode ? searchTargetKey : null,
        header: isHeading,
        child: ReaderAnnotations(
          selectable: selectable,
          links: readerLinks(p, display, start, end),
          annotations: annotations,
          searchRange: selected ? (start: from, end: to) : null,
          focusRange: focusRange,
          onOpenNote: editSourceNote,
        ),
      ),
    );
  }

  // Both entry points freeze the exact source range before focus can move.
  List<ContextMenuButtonItem> selectionAnnotationActions(
    String quote,
    Map<String, dynamic> locator,
  ) {
    final overlapping = overlappingHighlights(locator);
    return [
      ContextMenuButtonItem(
        label: tr(
          context,
          overlapping.isEmpty ? 'Highlight' : 'Remove highlight',
        ),
        onPressed: () {
          ContextMenuController.removeAny();
          queueHighlightWrite(
            () => overlapping.isEmpty
                ? widget.repo.saveHighlight(doc['id'], quote, locator)
                : widget.repo.removeHighlights(
                    doc['id'],
                    overlapping.map((h) => h['id'] as int).toList(),
                  ),
          );
        },
      ),
      ContextMenuButtonItem(
        label: tr(context, "Add note"),
        onPressed: () {
          ContextMenuController.removeAny();
          passageNote(quote, locator);
        },
      ),
      ContextMenuButtonItem(
        label: SpeechCopy().text('speak_note'),
        onPressed: capturingVoiceNote
            ? null
            : () {
                ContextMenuController.removeAny();
                speakNote(quote: quote, locator: locator);
              },
      ),
      ContextMenuButtonItem(
        label: tr(context, 'Change highlight color'),
        onPressed: () => chooseHighlightColor(locator),
      ),
      ContextMenuButtonItem(
        label: tr(context, 'Translate selection'),
        onPressed: () => translateSelectedText(quote),
      ),
    ];
  }

  Future<void> followSpeech(SpeechChunk chunk) async {
    final generation = ++audioFollowGeneration;
    final index = passageIndices[chunk.passageId];
    if (index == null) return;
    final display = passageDisplay(passages[index]);
    final source = chunk.source;
    final range = display.displayRange(source.start, source.end);
    if (range == null || display.text.isEmpty) return;
    if (pageMode || speedMode || guidedMode) {
      jump(chunk.passageId, fraction: range.start / display.text.length);
      return;
    }
    // Materialize distant passages, then use measured lines inside the passage.
    // A passage may be much taller than the entire viewport.
    if (!itemPositions.itemPositions.value.any(
      (position) => position.index == index + 1,
    )) {
      jump(chunk.passageId);
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        generation != audioFollowGeneration ||
        spokenChunk != chunk) {
      return;
    }
    await revealTextRange(
      ReaderOccurrence(chunk.passageId, range.start, range.end, ''),
      spokenPassageKey,
      following: true,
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
    await showSearchOccurrence(result);
  }

  Future<void> showSearchOccurrence(ReaderOccurrence result) async {
    final p = passages[passageIndices[result.passageId]!];
    final display = passageDisplay(p);
    setState(() => searchTarget = result);
    jump(result.passageId, fraction: result.start / display.text.length);
    if (pageMode || speedMode || guidedMode) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await revealTextRange(result, searchTargetKey);
  }

  Future<void> revealTextRange(
    ReaderOccurrence result,
    GlobalKey targetKey, {
    bool following = false,
  }) async {
    final p = passages[passageIndices[result.passageId]!];
    final display = passageDisplay(p);
    final targetContext = targetKey.currentContext;
    if (targetContext == null || !targetContext.mounted) return;
    final box = targetContext.findRenderObject();
    final viewport = viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox || viewport is! RenderBox) return;
    final painter = TextPainter(
      textAlign: readerAppearance.alignment.textAlign,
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
    final lineTop =
        box.localToGlobal(Offset(0, top)).dy -
        viewport.localToGlobal(Offset.zero).dy;
    // Keep the spoken line in a comfortable reading band without moving for
    // every sentence already visible. Search still aligns its exact match.
    if (following && lineTop >= 24 && lineTop < viewport.size.height * .65) {
      painter.dispose();
      return;
    }
    final offset = lineTop - (following ? viewport.size.height * .25 : 24);
    painter.dispose();
    await scrollOffset.animateScroll(
      offset: offset,
      duration: Duration(milliseconds: following ? 220 : 1),
    );
  }

  Future<void> readingSettings() async {
    pauseVisualReading();
    var openSearch = false;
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
                          tr(context, "Reader settings"),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: tr(context, "Close reader settings"),
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  ListTile(
                    leading: const Icon(Icons.image_outlined),
                    title: Text(tr(context, 'Set featured image')),
                    onTap: () async {
                      await chooseFeaturedImage(
                        context,
                        widget.repo,
                        doc['id'],
                      );
                      await load();
                    },
                  ),
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: appAppearance,
                    builder: (context, mode, _) => SwitchListTile(
                      title: Text(tr(context, "Dark theme")),
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: mode == ThemeMode.dark,
                      onChanged: (_) async {
                        try {
                          await appAppearance.toggle();
                        } catch (e) {
                          if (mounted) {
                            setState(
                              () => error = tr(
                                context,
                                "Could not save theme: {v0}",
                                [errorText(context, e)],
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                  ListTile(
                    leading: Icon(Icons.chrome_reader_mode_outlined),
                    title: Text(tr(context, "Reading mode")),
                  ),
                  RadioGroup<String>(
                    groupValue: readerMode,
                    onChanged: (mode) async {
                      if (mode == null) return;
                      Navigator.pop(context);
                      if (mode != readerMode) await changeReadingMode(mode);
                    },
                    child: Column(
                      children: [
                        RadioListTile<String>(
                          title: Text(tr(context, "Vertical scrolling")),
                          secondary: const Icon(Icons.swap_vert),
                          value: 'scroll',
                        ),
                        RadioListTile<String>(
                          title: Text(tr(context, "Page turning")),
                          secondary: const Icon(Icons.auto_stories_outlined),
                          value: 'pages',
                        ),
                        RadioListTile<String>(
                          title: Text(tr(context, "Speed reading")),
                          secondary: const Icon(Icons.speed),
                          subtitle: Text(
                            tr(
                              context,
                              "One word at a time · adjustable speed",
                            ),
                          ),
                          value: 'speed',
                        ),
                        RadioListTile<String>(
                          title: Text(tr(context, "Guided reading")),
                          secondary: const Icon(Icons.highlight_alt),
                          subtitle: Text(
                            tr(
                              context,
                              "Follow highlighted sentences or lines",
                            ),
                          ),
                          value: 'guided',
                        ),
                      ],
                    ),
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
                    title: Text(tr(context, "Find in text")),
                    leading: const Icon(Icons.search),
                    onTap: passages.isEmpty
                        ? null
                        : () {
                            openSearch = true;
                            Navigator.pop(context);
                          },
                  ),
                  ListTile(
                    title: Text(tr(context, "Collections and tags")),
                    leading: const Icon(Icons.folder_outlined),
                    onTap: () {
                      Navigator.pop(context);
                      organize();
                    },
                  ),
                  ListTile(
                    title: Text(tr(context, "Audio settings")),
                    leading: const Icon(Icons.settings_voice),
                    onTap: openReaderAudioSettings,
                  ),
                  ReadingPreferencesPanel(store: widget.repo.store),
                  ListTile(
                    title: Text(tr(context, "Delete file and notes")),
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
                          setState(
                            () => error = tr(
                              context,
                              "Could not delete source: {v0}",
                              [errorText(context, e)],
                            ),
                          );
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
        setState(
          () => error = tr(context, "Could not load reading settings: {v0}", [
            errorText(context, e),
          ]),
        );
      }
    }
    // Finish refreshing settings before search can install a new match.
    if (mounted && openSearch) await findInText();
  }

  Future<void> changeReadingMode(String mode) async {
    if ((translationRunning || translationViews.isNotEmpty) &&
        mode != 'scroll') {
      return;
    }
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
      if (mounted) {
        setState(
          () => error = tr(context, "Could not save reading mode: {v0}", [
            errorText(context, e),
          ]),
        );
      }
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
        if (open) {
          pauseVisualReading();
          selectedQuote = null;
          selectedLocator = null;
          selectionRevision.value++;
        }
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
        child: TapRegion(
          onTapOutside: (_) {
            if (noteActionsExpanded) {
              setState(() => noteActionsExpanded = false);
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
                      ? tr(context, "Add note here")
                      : tr(context, "Notes here ({v0}) or add note", [
                          positionNotes.length,
                        ]),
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
      ),
      bottomSheet: voiceCapture,
      bottomNavigationBar: listening
          ? SpeechPlayer(
              key: speechPlayerKey,
              repo: widget.repo,
              transport: widget.speechTransport,
              document: doc,
              passages: passages,
              display: (p) => passageDisplay(p, forSpeech: true),
              startPassage: listeningPassage,
              startOffset: listeningOffset,
              currentPassage: () => activePassage,
              onClose: () => setState(() {
                listening = false;
                spokenChunk = null;
              }),
              onFollow: (chunk) => unawaited(followSpeech(chunk)),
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
                        label: tr(context, "Reading position"),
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
                                  semanticsLabel: tr(
                                    context,
                                    "Notes at passage {v0}",
                                    [i + 1],
                                  ),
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
        bottom: translationStatus == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(58),
                child: Column(
                  children: [
                    if (translationRunning) const LinearProgressIndicator(),
                    Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              translationStatus!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          icon: Icon(
                            translationOriginal
                                ? Icons.translate
                                : Icons.article_outlined,
                          ),
                          label: Text(
                            tr(
                              context,
                              translationOriginal
                                  ? 'Show translation'
                                  : 'Show original',
                            ),
                          ),
                          onPressed: () => setState(() {
                            translationOriginal = !translationOriginal;
                            selectedQuote = null;
                            selectedLocator = null;
                            listening = false;
                          }),
                        ),
                        if (translationRunning)
                          IconButton(
                            tooltip: tr(context, 'Cancel'),
                            icon: const Icon(Icons.stop),
                            onPressed: () => setState(() {
                              translationEpoch++;
                              translationRunning = false;
                              translationStatus = tr(
                                context,
                                'Translation stopped',
                              );
                            }),
                          ),
                        if (!translationRunning)
                          IconButton(
                            tooltip: tr(context, 'Close'),
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              translationViews.clear();
                              translationStatus = null;
                              translationOriginal = false;
                              selectedQuote = null;
                              selectedLocator = null;
                              listening = false;
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        title: ValueListenableBuilder<int>(
          valueListenable: selectionRevision,
          builder: (context, _, child) => selectedQuote == null
              ? Text(doc['title'], maxLines: 1, overflow: TextOverflow.ellipsis)
              : const SizedBox.shrink(),
        ),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: selectionRevision,
            builder: (context, _, child) {
              final quote = selectedQuote;
              final locator = selectedLocator == null
                  ? null
                  : Map<String, dynamic>.from(selectedLocator!);
              if (quote != null && locator != null) {
                final actions = selectionAnnotationActions(quote, locator);
                return SizedBox(
                  width: (MediaQuery.sizeOf(context).width - 120).clamp(
                    0.0,
                    240.0,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: tr(context, 'Copy'),
                          constraints: const BoxConstraints.tightFor(width: 40),
                          padding: const EdgeInsets.all(4),
                          icon: const Icon(Icons.copy_outlined),
                          onPressed: () {
                            ContextMenuController.removeAny();
                            Clipboard.setData(ClipboardData(text: quote));
                          },
                        ),
                        for (var i = 0; i < actions.length; i++)
                          IconButton(
                            tooltip: actions[i].label,
                            constraints: const BoxConstraints.tightFor(
                              width: 40,
                            ),
                            padding: const EdgeInsets.all(4),
                            icon: Icon(
                              [
                                overlappingHighlights(locator).isEmpty
                                    ? Icons.highlight_outlined
                                    : Icons.delete_outline,
                                Icons.edit_note_outlined,
                                Icons.mic_none_outlined,
                                Icons.palette_outlined,
                                Icons.translate_outlined,
                              ][i],
                            ),
                            onPressed: actions[i].onPressed,
                          ),
                      ],
                    ),
                  ),
                );
              }
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: tr(context, "Share document"),
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () {
                      pauseVisualReading();
                      showDocumentActions(context, widget.repo, doc);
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
                    tooltip: tr(context, 'Local translation'),
                    icon: const Icon(Icons.translate),
                    onPressed: translationRunning ? null : chooseTranslation,
                  ),
                ],
              );
            },
          ),
          IconButton(
            onPressed: readingSettings,
            tooltip: tr(context, "Reading settings"),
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
                    textAlign: readerAppearance.alignment.textAlign,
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
                            () => error = tr(
                              context,
                              "Could not save guided reading speed: {v0}",
                              [errorText(context, e)],
                            ),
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
                            () => error = tr(
                              context,
                              "Could not save guided reading mode: {v0}",
                              [errorText(context, e)],
                            ),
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
                            () => error = tr(
                              context,
                              "Could not save reading speed: {v0}",
                              [errorText(context, e)],
                            ),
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
                      label: Text(tr(context, "Images")),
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
                    textAlign: readerAppearance.alignment.textAlign,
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
                          FeaturedImage(doc, height: 220),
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
                              child: Text(
                                tr(context, "Open original source ↗"),
                              ),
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
                            Text(
                              tr(
                                context,
                                "Saved. Readable content will be prepared when online.",
                              ),
                            ),
                          if ([
                            'failed',
                            'unsupported',
                            'partial',
                          ].contains(doc['extraction_status']))
                            Column(
                              children: [
                                Text(
                                  tr(context, "Content {v0}. {v1}", [
                                    statusLabel(
                                      context,
                                      '${doc['extraction_status']}',
                                    ),
                                    errorText(
                                      context,
                                      doc['extraction_error_code'] ?? '',
                                    ),
                                  ]),
                                ),
                                TextButton(
                                  onPressed: () => act(() async {
                                    await widget.repo.retryLocal(doc);
                                  }),
                                  child: Text(tr(context, "Retry extraction")),
                                ),
                              ],
                            ),
                          if (pdf != null) ...[
                            Text(
                              tr(context, "Original PDF"),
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
                              label: Text(tr(context, "Read PDF full screen")),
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
                              tr(context, "Extracted text"),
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
                              tr(
                                context,
                                "Use the original PDF above for its page layout, titles, and figures. Extracted text supports highlights and notes; columns and formatting may differ.",
                              ),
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
                                  tr(context, "Page {v0}", [p['page']]),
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
                                          tr(context, "Highlighted: {v0}", [
                                            h['selected_text'],
                                          ]),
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
                                          child: Text(
                                            tr(context, "Add passage note"),
                                          ),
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
                            child: Text(tr(context, "Mark complete")),
                          ),
                        const Divider(height: 45),
                        Text(
                          tr(context, "Source notes"),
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
                                    child: Text(tr(context, "Edit note")),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      final id =
                                          n['metadata_json']?['source_reference']?['locator_json']?['passage_id'];
                                      if (id != null) jump(id);
                                    },
                                    child: Text(tr(context, "Go to passage")),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        chooseDraft(context, widget.repo, n),
                                    child: Text(tr(context, "Add to draft")),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Text(
                          tr(
                            context,
                            "Select text in a passage and choose Add passage note.",
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
    );
  }

  Future<void> openReaderAudioSettings() async {
    Navigator.of(context).pop();
    if (!listening) {
      setState(() {
        listening = true;
        listeningPassage = activePassage;
        listeningOffset = null;
      });
    }
    for (var attempt = 0; attempt < 12; attempt++) {
      await WidgetsBinding.instance.endOfFrame;
      final player = speechPlayerKey.currentState;
      if (player != null) {
        await player.openSettings();
        return;
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SpeechCopy().text('audio_settings_unavailable')),
        ),
      );
    }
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
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(tr(context, "Organize source")),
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
                  decoration: InputDecoration(
                    labelText: tr(context, "Tags, separated by commas"),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr(context, "Cancel")),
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
                if (context.mounted) Navigator.pop(context);
                await load();
                unawaited(widget.repo.sync());
              },
              child: Text(tr(context, "Save")),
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
