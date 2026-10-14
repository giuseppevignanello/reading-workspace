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
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data/api.dart';
import 'data/store.dart';
import 'data/repository.dart';
import 'data/local_content.dart';
import 'data/billing.dart';
import 'multi_source_ai.dart';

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Workmanager().initialize(backgroundSync);
  runApp(const ReadingApp());
}

class ReadingApp extends StatelessWidget {
  const ReadingApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Reading Workspace',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff365e43)),
      scaffoldBackgroundColor: const Color(0xfffafbf7),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xfffafbf7)),
    ),
    home: const Workspace(),
  );
}

class Workspace extends StatefulWidget {
  const Workspace({super.key});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> with WidgetsBindingObserver {
  final api = WorkspaceApi();
  WorkspaceRepository? repo;
  Map<String, dynamic>? user;
  bool loading = true, busy = false;
  String? error;
  int tab = 0;
  String filter = 'all';
  List<Map<String, dynamic>> docs = [],
      notes = [],
      collections = [],
      searchResults = [];
  StreamSubscription<List<SharedMediaFile>>? sharing;
  Timer? timer;
  String? sharedUrl;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    restore();
    sharing = ReceiveSharingIntent.instance.getMediaStream().listen(
      receive,
      onError: (e) =>
          setState(() => error = 'Could not receive the shared link.'),
    );
    ReceiveSharingIntent.instance.getInitialMedia().then((files) async {
      await receive(files);
      await ReceiveSharingIntent.instance.reset();
    });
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
    sharedUrl = await secure.read(key: 'pending_share');
    final token = await secure.read(key: 'token');
    final identity = await secure.read(key: 'user');
    api.token = token;
    user = identity == null ? null : jsonDecode(identity);
    final databasePath = await secure.read(key: 'active_database');
    repo = WorkspaceRepository(
      api,
      await LocalStore.open(
        databasePath == null && user != null ? user!['id'] : 0,
        databasePath: databasePath,
      ),
      content: localContent(),
    );
    await repo!.restoreMode();
    await refresh();
    if (repo!.cloudActive) unawaited(sync());
    if (sharedUrl != null) await saveShared();
    if (mounted) setState(() => loading = false);
  }

  Future<void> receive(List<SharedMediaFile> files) async {
    for (final file in files) {
      final match = RegExp(r'https?://[^\s<>]+').firstMatch(file.path);
      if (match != null) {
        sharedUrl = match.group(0);
        await secure.write(key: 'pending_share', value: sharedUrl);
        if (repo != null) saveShared();
        break;
      }
    }
  }

  Future<void> saveShared() async {
    final url = sharedUrl;
    if (url == null || repo == null) return;
    await act(() async {
      await repo!.capture(url);
      sharedUrl = null;
      await secure.delete(key: 'pending_share');
      await refresh();
      if (mounted) {
        setState(() => tab = 1);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Link saved on this device.')),
        );
      }
      unawaited(sync());
    });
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
    final url = TextEditingController(), tags = TextEditingController();
    int? collection;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Save a link'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Article URL',
                    hintText: 'https://…',
                  ),
                ),
                TextField(
                  controller: tags,
                  decoration: const InputDecoration(
                    labelText: 'Tags, separated by commas',
                  ),
                ),
                DropdownButton<int>(
                  value: collection,
                  hint: const Text('Collection (optional)'),
                  isExpanded: true,
                  items: collections
                      .map(
                        (c) => DropdownMenuItem<int>(
                          value: c['id'],
                          child: Text(c['name']),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDialog(() => collection = v),
                ),
                const Text('Saved and processed on this device.'),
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
                try {
                  await repo!.capture(
                    url.text.trim(),
                    tags: tags.text
                        .split(',')
                        .map((t) => t.trim())
                        .where((t) => t.isNotEmpty)
                        .toList(),
                    collectionIds: collection == null ? [] : [collection!],
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  await refresh();
                  unawaited(sync());
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx)
                        .showSnackBar(SnackBar(content: Text(e.toString())));
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    url.dispose();
    tags.dispose();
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
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SourceReader(document: doc, repo: repo!),
      ),
    );
    await refresh();
    unawaited(sync());
  }

  Future<void> noteEditor([Map<String, dynamic>? note]) async {
    final text = TextEditingController(text: note?['body'] ?? '');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(note == null ? 'New note' : 'Edit note'),
        content: TextField(
          controller: text,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'What would you like to remember?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (text.text.trim().isEmpty) return;
              if (note == null) {
                await repo!.createNote(text.text);
              } else {
                await repo!.updateNote(note, text.text);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              await refresh();
              unawaited(sync());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    text.dispose();
  }

  Future<void> createCollection() async {
    final text = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New collection'),
        content: TextField(
          controller: text,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              if (text.text.trim().isEmpty) return;
              await repo!.createCollection(text.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
              await refresh();
              unawaited(sync());
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    text.dispose();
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
                    '${d['extraction_status']} · ${d['reading_status']}',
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
    final labels = ['Home', 'Inbox', 'Search', 'AI', 'Library'];
    return Scaffold(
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
          padding: const EdgeInsets.all(20),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Card(
                color: const Color(0xfff5e9df),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('$error\nSaved edits remain in your outbox.'),
                ),
              ),
            if (tab == 0) ...[
              Text(
                'Welcome back, ${user?['name'] ?? 'reader'}.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 20),
              Text(
                'Continue reading',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              documentList(
                docs.where((d) => d['reading_status'] == 'reading').toList(),
              ),
              const SizedBox(height: 20),
              Text(
                'Recently saved',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              documentList(docs.take(8).toList()),
              const SizedBox(height: 20),
              Text(
                'Recent notes',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ...notes
                  .take(3)
                  .map(
                    (n) => ListTile(
                      title: Text(n['body']),
                      onTap: () => noteEditor(n),
                    ),
                  ),
            ],
            if (tab == 1) ...[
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
                      (d) =>
                          d['archived'] != true &&
                          (filter == 'all' || d['reading_status'] == filter),
                    )
                    .toList(),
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
            if (tab == 3 && !repo!.cloudActive) ...[
              const Text('AI and cloud sync require an active subscription.'),
              FilledButton(
                onPressed: () => act(upgrade),
                child: const Text('Upgrade or resume subscription'),
              ),
            ],
            if (tab == 3 && repo!.cloudActive)
              MultiSourceAi(repo: repo!, documents: docs, onOpen: openDoc),
            if (tab == 4) ...[
              Text(
                'All saved sources',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              documentList(docs),
              const Divider(),
              Row(
                children: [
                  Text('Notes', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  TextButton(
                    onPressed: () => noteEditor(),
                    child: const Text('New note'),
                  ),
                ],
              ),
              ...notes.map(
                (n) => ListTile(
                  title: Text(n['body']),
                  onTap: () => noteEditor(n),
                ),
              ),
              const Divider(),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addLink,
        icon: const Icon(Icons.add),
        label: const Text('Save link'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            label: 'Inbox',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            label: 'AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            label: 'Library',
          ),
        ],
      ),
    );
  }

  Future<void> settings() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                repo!.cloudActive ? 'Cloud subscription' : 'Free · local only',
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
  const SourceReader({super.key, required this.document, required this.repo});
  @override
  State<SourceReader> createState() => _SourceReaderState();
}

class _SourceReaderState extends State<SourceReader> {
  late Map<String, dynamic> doc;
  List<Map<String, dynamic>> notes = [], highlights = [];
  double size = 19;
  bool dark = false, busy = false;
  String? error;
  final note = TextEditingController(), question = TextEditingController();
  Map<String, dynamic>? answer;
  Uint8List? pdf;
  final keys = <String, GlobalKey>{};
  @override
  void initState() {
    super.initState();
    doc = widget.document;
    load();
  }

  @override
  void dispose() {
    note.dispose();
    question.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final fresh = await widget.repo.store.get('documents', doc['id']);
    final n = await widget.repo.store.all('notes'),
        h = await widget.repo.store.all('highlights');
    if (mounted) {
      setState(() {
        doc = fresh ?? doc;
        notes = n.where((n) => n['document_id'] == doc['id']).toList();
        highlights = h.where((h) => h['document_id'] == doc['id']).toList();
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
    final progress = await widget.repo.store.get('reading_progress', doc['id']);
    final passage =
        widget.document['open_passage_id'] ??
        progress?['position_data_json']?['passage_id'];
    if (passage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = keys[passage]?.currentContext;
        if (ctx != null) Scrollable.ensureVisible(ctx);
      });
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

  void jump(String id) {
    final ctx = keys[id]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final passages = (doc['passages'] as List? ?? [])
        .map((p) => Map<String, dynamic>.from(p))
        .toList();
    return Scaffold(
      backgroundColor: dark ? const Color(0xff253229) : const Color(0xfffaf8f1),
      appBar: AppBar(
        title: Text(doc['title'], maxLines: 1),
        actions: [
          IconButton(
            onPressed: organize,
            icon: const Icon(Icons.folder_outlined),
            tooltip: 'Collections and tags',
          ),
          IconButton(
            onPressed: () => setState(() => dark = !dark),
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
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            doc['title'],
            style: TextStyle(
              fontFamily: 'Georgia',
              fontSize: 30,
              color: dark ? Colors.white : const Color(0xff354333),
            ),
          ),
          if (doc['original_url'] != null)
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(doc['original_url']),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('Open original source ↗'),
            ),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          if (busy) const LinearProgressIndicator(),
          if (['queued', 'processing'].contains(doc['extraction_status']))
            const Text('Saved. Readable content will be prepared when online.'),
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
                    if (widget.repo.cloudActive && doc['id'] > 0) {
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
          if (pdf != null)
            SizedBox(
              height: 600,
              child: PdfViewer.data(
                pdf!,
                sourceName: 'source-${doc['id']}.pdf',
              ),
            ),
          ...passages.asMap().entries.map((entry) {
            final p = entry.value, id = p['id'] as String;
            final text = p['text'] as String;
            final key = keys.putIfAbsent(id, () => GlobalKey());
            return Padding(
              key: key,
              padding: const EdgeInsets.only(top: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    text,
                    style: TextStyle(
                      fontSize: p['type'].toString().startsWith('h')
                          ? size + 5
                          : size,
                      height: 1.8,
                      color: dark
                          ? const Color(0xffe3e8dd)
                          : const Color(0xff3d4639),
                    ),
                    contextMenuBuilder: (context, state) {
                      final buttons = state.contextMenuButtonItems;
                      return AdaptiveTextSelectionToolbar.buttonItems(
                        anchors: state.contextMenuAnchors,
                        buttonItems: [
                          ...buttons,
                          ContextMenuButtonItem(
                            label: 'Highlight',
                            onPressed: () {
                              final selection =
                                  state.textEditingValue.selection;
                              final selected = text.substring(
                                selection.start,
                                selection.end,
                              );
                              final start = text
                                  .substring(0, selection.start)
                                  .runes
                                  .length;
                              final end = start + selected.runes.length;
                              ContextMenuController.removeAny();
                              act(
                                () =>
                                    widget.repo.highlight(doc['id'], selected, {
                                      'passage_id': id,
                                      'start': start,
                                      'end': end,
                                      'content_hash': doc['content_hash'],
                                    }),
                              );
                            },
                          ),
                        ],
                      );
                    },
                  ),
                  ...highlights
                      .where((h) => h['locator_json']['passage_id'] == id)
                      .map(
                        (h) => Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(8),
                          color: const Color(0xfff1e7b7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Highlighted: ${h['selected_text']}'),
                              if (h['note_text'] != null) Text(h['note_text']),
                              TextButton(
                                onPressed: () => highlightNote(h),
                                child: const Text('Add or edit note'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  TextButton(
                    onPressed: () => act(
                      () => widget.repo.progress(
                        doc['id'],
                        id,
                        (entry.key + 1) / passages.length,
                      ),
                    ),
                    child: const Text('Resume here'),
                  ),
                ],
              ),
            );
          }),
          if (passages.isNotEmpty)
            FilledButton(
              onPressed: () => act(
                () => widget.repo.progress(doc['id'], passages.last['id'], 1),
              ),
              child: const Text('Mark complete'),
            ),
          const Divider(height: 45),
          Text('Source notes', style: Theme.of(context).textTheme.titleLarge),
          ...notes.map(
            (n) => Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(n['body']),
              ),
            ),
          ),
          TextField(
            controller: note,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'What stands out?'),
          ),
          TextButton(
            onPressed: () => act(() async {
              if (note.text.trim().isEmpty) return;
              await widget.repo.createNote(note.text, documentId: doc['id']);
              note.clear();
            }),
            child: const Text('Save note'),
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
              decoration: const InputDecoration(hintText: 'Ask a question…'),
            ),
            FilledButton(
              onPressed: busy ? null : ask,
              child: const Text('Ask'),
            ),
            if (answer != null) ...[
              SelectableText(answer!['message']['content']),
              ...(answer!['message']['citations'] as List).map(
                (c) => TextButton(
                  onPressed: () => jump(c['source_locator_json']['passage_id']),
                  child: Text(c['quoted_text']),
                ),
              ),
            ],
          ],
        ],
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

  Future<void> highlightNote(Map<String, dynamic> h) async {
    final text = TextEditingController(text: h['note_text'] ?? '');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Passage note'),
        content: TextField(controller: text, maxLines: 5),
        actions: [
          FilledButton(
            onPressed: () async {
              await widget.repo.annotateHighlight(h, text.text);
              if (ctx.mounted) Navigator.pop(ctx);
              await load();
              unawaited(widget.repo.sync());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    text.dispose();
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
