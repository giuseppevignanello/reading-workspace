import 'package:flutter/material.dart';

import 'data/repository.dart';

class MultiSourceAi extends StatefulWidget {
  final WorkspaceRepository repo;
  final List<Map<String, dynamic>> documents;
  final Future<void> Function(Map<String, dynamic>) onOpen;
  const MultiSourceAi({
    super.key,
    required this.repo,
    required this.documents,
    required this.onOpen,
  });
  @override
  State<MultiSourceAi> createState() => _MultiSourceAiState();
}

class _MultiSourceAiState extends State<MultiSourceAi> {
  final selected = <int>{}, question = TextEditingController();
  Map<String, dynamic>? answer;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  Future<void> ask({bool summary = false}) async {
    if (!widget.repo.cloudActive || selected.isEmpty) return;
    setState(() => busy = true);
    try {
      final result = Map<String, dynamic>.from(
        await widget.repo.api.call(
          summary ? 'ai/summarize' : 'ai/ask',
          method: 'POST',
          body: {
            'document_ids': selected.toList(),
            if (!summary) 'question': question.text,
            if (!summary && answer != null)
              'conversation_id': answer!['conversation_id'],
          },
        ),
      );
      if (mounted) {
        setState(() {
          answer = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Ask across up to ten saved sources. Enable AI consent in Settings.',
      ),
      ...widget.documents
          .where((d) => ['ready', 'partial'].contains(d['extraction_status']))
          .map(
            (doc) => CheckboxListTile(
              title: Text(doc['title']),
              value: selected.contains(doc['id']),
              onChanged:
                  busy ||
                      (!selected.contains(doc['id']) && selected.length >= 10)
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        selected.add(doc['id']);
                      } else {
                        selected.remove(doc['id']);
                      }
                      answer = null;
                    }),
            ),
          ),
      TextField(
        controller: question,
        maxLength: 2000,
        decoration: const InputDecoration(labelText: 'Question across sources'),
      ),
      TextButton(
        onPressed: busy || selected.isEmpty ? null : ask,
        child: const Text('Ask selected sources'),
      ),
      TextButton(
        onPressed: busy || selected.isEmpty ? null : () => ask(summary: true),
        child: const Text('Summarize selected sources'),
      ),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Text(error!),
      if (answer != null) ...[
        SelectableText(answer!['message']['content']),
        if (answer!['insufficient_evidence'] == true)
          const Text('The selected sources do not provide enough evidence.'),
        ...(answer!['message']['citations'] as List).map(
          (citation) => TextButton(
            onPressed: () {
              final docs = widget.documents.where(
                (d) => d['id'] == citation['document_id'],
              );
              if (docs.isNotEmpty) {
                widget.onOpen({
                  ...docs.first,
                  'open_passage_id':
                      citation['source_locator_json']['passage_id'],
                });
              }
            },
            child: Text(citation['quoted_text']),
          ),
        ),
      ],
    ],
  );
}
