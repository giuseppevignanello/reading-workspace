import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

/// The input controller lives until the dialog route finishes its exit animation.
class CreateCollectionDialog extends StatefulWidget {
  final Future<void> Function(String name) onCreate;
  const CreateCollectionDialog({super.key, required this.onCreate});

  @override
  State<CreateCollectionDialog> createState() => _CreateCollectionDialogState();
}

class _CreateCollectionDialogState extends State<CreateCollectionDialog> {
  final name = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> create() async {
    final value = name.text.trim();
    if (saving || value.isEmpty) return;
    if (value.runes.length > 100) {
      setState(
        () => error = tr(context, "Use at most 100 characters for the name."),
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.onCreate(value);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = tr(context, "Could not create collection: {v0}", [
            errorText(context, e),
          ]),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, "New collection")),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: name,
            enabled: !saving,
            maxLength: 100,
            decoration: InputDecoration(labelText: tr(context, "Name")),
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => create(),
          ),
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
        onPressed: saving || name.text.trim().isEmpty ? null : create,
        child: Text(saving ? tr(context, "Creating…") : tr(context, "Create")),
      ),
    ],
  );
}
