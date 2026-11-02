import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'native_speech.dart';
import 'speech_language.dart';
import 'voice_pack_store.dart';
import 'voice_licenses.dart';

Future<void> showVoicePacks(BuildContext context) => Navigator.of(context)
    .push<void>(MaterialPageRoute(builder: (_) => const VoicePackManager()));

class VoicePackManager extends StatefulWidget {
  final VoicePackStore? store;
  const VoicePackManager({super.key, this.store});
  @override
  State<VoicePackManager> createState() => _VoicePackManagerState();
}

class _VoicePackManagerState extends State<VoicePackManager>
    with WidgetsBindingObserver {
  VoicePackStore get store => widget.store ?? VoicePackStore.instance;
  bool loading = true, loadFailed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    registerVoiceLicenses();
    store.beforeRemove ??= NativeSpeech.stopAll;
    unawaited(load());
  }

  Future<void> load() async {
    try {
      await store.load();
    } catch (_) {
      loadFailed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.cancel(); // Downloading requires this explicit foreground flow.
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      store.cancel();
    }
  }

  String size(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr(context, 'Offline reading voices'))),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            tr(
              context,
              'Download only the voices you need. After installation, reading works without internet. Your documents and notes never leave this device.',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            tr(
              context,
              'Voice downloads connect to GitHub. Reading voices do not install dictation languages.',
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (loadFailed)
            Text(
              tr(
                context,
                'Could not read installed voices. Reopen this screen to retry.',
              ),
            ),
          if (store.error != null)
            Text(
              tr(
                context,
                store.error == 'voice_remove_failed'
                    ? 'Could not remove this voice. Try again.'
                    : 'Voice download or verification failed. Check your connection and free space, then retry.',
              ),
            ),
          for (final pack in store.catalog)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${speechLanguageLabel(pack.locale)} · ${pack.name}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      store.installed.containsKey(pack.id)
                          ? tr(context, 'Installed · {v0}', [
                              size(store.installedBytes[pack.id] ?? 0),
                            ])
                          : tr(
                              context,
                              '{v0} download · about 37 MB installed',
                              [size(pack.downloadBytes)],
                            ),
                    ),
                    if (store.active == pack.id) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value:
                            store.unpacking ||
                                store.installed.containsKey(pack.id)
                            ? null
                            : store.received / pack.downloadBytes,
                      ),
                      Text(
                        tr(
                          context,
                          store.installed.containsKey(pack.id)
                              ? 'Removing voice…'
                              : store.unpacking
                              ? 'Verifying and installing…'
                              : 'Downloading…',
                        ),
                      ),
                      if (!store.installed.containsKey(pack.id))
                        TextButton(
                          onPressed: store.cancel,
                          child: Text(tr(context, 'Cancel download')),
                        ),
                    ] else
                      TextButton.icon(
                        icon: Icon(
                          store.installed.containsKey(pack.id)
                              ? Icons.delete_outline
                              : Icons.download_outlined,
                        ),
                        onPressed: loading || loadFailed || store.active != null
                            ? null
                            : () async {
                                if (store.installed.containsKey(pack.id)) {
                                  await store.remove(pack);
                                } else {
                                  await store.install(pack);
                                }
                              },
                        label: Text(
                          tr(
                            context,
                            store.installed.containsKey(pack.id)
                                ? 'Remove voice'
                                : 'Download voice',
                          ),
                        ),
                      ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(tr(context, 'Voice credits')),
                      children: [SelectableText(pack.attribution)],
                    ),
                  ],
                ),
              ),
            ),
          Text(
            tr(
              context,
              'Installed system voices remain available in the reader. Removing a downloaded voice stops listening and keeps your documents, notes and reading position.',
            ),
          ),
          TextButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'Reading Workspace',
            ),
            child: Text(tr(context, 'Open-source licenses')),
          ),
        ],
      ),
    ),
  );
}
