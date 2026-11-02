import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

/// Own controllers for the entire dialog route, including its exit animation.
class CaptureDialog extends StatefulWidget {
  final List<Map<String, dynamic>> collections;
  final Future<void> Function(String, List<String>, List<int>) onSave;
  const CaptureDialog({
    super.key,
    required this.collections,
    required this.onSave,
  });
  @override
  State<CaptureDialog> createState() => _CaptureDialogState();
}

class _CaptureDialogState extends State<CaptureDialog> {
  final url = TextEditingController(), tags = TextEditingController();
  int? collection;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    url.dispose();
    tags.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onSave(
        url.text.trim(),
        tags.text
            .split(',')
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList(),
        collection == null ? [] : [collection!],
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, "Save a link")),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: url,
            keyboardType: TextInputType.url,
            enabled: !saving,
            decoration: InputDecoration(
              labelText: tr(context, "Article URL"),
              hintText: 'https://…',
            ),
          ),
          TextField(
            controller: tags,
            enabled: !saving,
            decoration: InputDecoration(
              labelText: tr(context, "Tags, separated by commas"),
            ),
          ),
          DropdownButton<int>(
            value: collection,
            hint: Text(tr(context, "Collection (optional)")),
            isExpanded: true,
            items: widget.collections
                .map(
                  (c) => DropdownMenuItem<int>(
                    value: c['id'],
                    child: Text(c['name']),
                  ),
                )
                .toList(),
            onChanged: saving
                ? null
                : (value) => setState(() => collection = value),
          ),
          Text(tr(context, "Saved and processed on this device.")),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: Text(tr(context, "Cancel")),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: Text(saving ? tr(context, "Saving…") : tr(context, "Save")),
      ),
    ],
  );
}
