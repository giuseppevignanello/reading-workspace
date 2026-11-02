import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/reading_preferences.dart';
import '../data/store.dart';

/// Reusable global controls, shared by workspace Settings and the reader.
class ReadingPreferencesPanel extends StatefulWidget {
  final LocalStore store;
  const ReadingPreferencesPanel({super.key, required this.store});
  @override
  State<ReadingPreferencesPanel> createState() =>
      _ReadingPreferencesPanelState();
}

class _ReadingPreferencesPanelState extends State<ReadingPreferencesPanel> {
  ReadingPreferences? _value;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await ReadingPreferences.load(widget.store);
      if (mounted) {
        setState(() {
          _value = value;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = tr(context, "Could not load reading settings: {v0}", [
            e,
          ]),
        );
      }
    }
  }

  Future<void> _save(bool headers, bool value) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.setMeta(
        headers ? ReadingPreferences.headersKey : ReadingPreferences.footersKey,
        '$value',
      );
      if (mounted) {
        setState(
          () => _value = ReadingPreferences(
            hideHeaders: headers ? value : _value!.hideHeaders,
            hideFooters: headers ? _value!.hideFooters : value,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = tr(context, "Could not save reading settings: {v0}", [
            e,
          ]),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        tr(context, "Reading settings"),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      Text(
        tr(
          context,
          "Applies to all extracted reading text in this workspace. Repeated PDF page margins are detected automatically; original files stay unchanged.",
        ),
      ),
      SwitchListTile(
        title: Text(tr(context, "Hide repeated headers")),
        value: _value?.hideHeaders ?? false,
        onChanged: _value == null || _saving ? null : (v) => _save(true, v),
      ),
      SwitchListTile(
        title: Text(tr(context, "Hide repeated footers")),
        subtitle: Text(
          tr(context, "Keep off to retain footer text and references."),
        ),
        value: _value?.hideFooters ?? false,
        onChanged: _value == null || _saving ? null : (v) => _save(false, v),
      ),
      Text(
        tr(
          context,
          "Requires repeated text at explicit page boundaries. Unique footnotes and documents without page boundaries are kept.",
        ),
      ),
      if (_error != null) ...[
        Text(_error!, style: const TextStyle(color: Colors.red)),
        if (_value == null)
          TextButton(onPressed: _load, child: Text(tr(context, "Retry"))),
      ],
    ],
  );
}
