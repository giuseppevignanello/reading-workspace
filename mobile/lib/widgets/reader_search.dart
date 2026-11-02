import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'reader_text.dart';

/// Transient UTF-16 display offsets, never persisted as annotation locators.
class ReaderOccurrence {
  final String passageId;
  final int start, end;
  final String snippet;
  const ReaderOccurrence(this.passageId, this.start, this.end, this.snippet);
}

List<ReaderOccurrence> findReaderOccurrences(
  Map<String, ReaderText> displays,
  String query,
) {
  final needle = query.trim();
  if (needle.isEmpty) return [];
  final pattern = RegExp(
    RegExp.escape(needle),
    caseSensitive: false,
    unicode: true,
  );
  return [
    for (final entry in displays.entries)
      for (final match in pattern.allMatches(entry.value.text))
        ReaderOccurrence(
          entry.key,
          match.start,
          match.end,
          _snippet(entry.value.text, match.start, match.end),
        ),
  ];
}

String _snippet(String text, int start, int end) {
  var left = (start - 60).clamp(0, text.length);
  var right = (end + 80).clamp(0, text.length);
  // Keep preview boundaries outside UTF-16 surrogate pairs.
  if (left > 0 &&
      text.codeUnitAt(left) >= 0xdc00 &&
      text.codeUnitAt(left) <= 0xdfff) {
    left--;
  }
  if (right < text.length &&
      text.codeUnitAt(right) >= 0xdc00 &&
      text.codeUnitAt(right) <= 0xdfff) {
    right++;
  }
  return '${left > 0 ? '…' : ''}${text.substring(left, right)}${right < text.length ? '…' : ''}';
}

class ReaderSearchSheet extends StatefulWidget {
  final Map<String, ReaderText> displays;
  const ReaderSearchSheet({super.key, required this.displays});
  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  String query = '';
  List<ReaderOccurrence> results = [];
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(tr(context, "Find in text"))),
              IconButton(
                tooltip: tr(context, "Close search"),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          TextField(
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr(context, "Search this text"),
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() {
              query = value;
              results = findReaderOccurrences(widget.displays, value);
            }),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              query.trim().isEmpty
                  ? tr(context, "Enter a word or phrase.")
                  : results.isEmpty
                  ? tr(context, "No occurrences found.")
                  : tr(
                      context,
                      results.length == 1
                          ? '{v0} occurrence'
                          : '{v0} occurrences',
                      [results.length],
                    ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: results.length,
              itemBuilder: (context, index) => ListTile(
                leading: Text('${index + 1}'),
                title: Text(
                  results[index].snippet,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, results[index]),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
