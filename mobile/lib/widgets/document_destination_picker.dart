import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/repository.dart';

class DocumentDestinationPicker extends StatefulWidget {
  final WorkspaceRepository repo;
  final Map<String, dynamic> note;
  final List<Map<String, dynamic>> drafts;
  const DocumentDestinationPicker({
    super.key,
    required this.repo,
    required this.note,
    required this.drafts,
  });
  @override
  State<DocumentDestinationPicker> createState() =>
      _DocumentDestinationPickerState();
}

class _DocumentDestinationPickerState extends State<DocumentDestinationPicker> {
  final title = TextEditingController();
  bool saving = false;
  String? error;
  late final drafts = [...widget.drafts];
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> append(Map<String, dynamic>? draft) async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (draft == null) {
        draft = await widget.repo.createDraft(title: title.text);
        drafts.add(draft);
        title.clear();
      }
      await widget.repo.appendSourceNote(draft, widget.note);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = errorText(context, e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .6,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr(context, "Add to document"),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (error != null) Text(error!),
            for (final draft in drafts)
              ListTile(
                title: Text(draft['title'] ?? tr(context, "Untitled document")),
                enabled: !saving,
                onTap: () => append(draft),
                trailing: const Icon(Icons.post_add),
              ),
            TextField(
              controller: title,
              enabled: !saving,
              maxLength: 255,
              decoration: InputDecoration(
                labelText: tr(context, "New document title"),
              ),
            ),
            FilledButton(
              onPressed: saving ? null : () => append(null),
              child: Text(
                saving
                    ? tr(context, "Adding…")
                    : tr(context, "Create document and add note"),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
