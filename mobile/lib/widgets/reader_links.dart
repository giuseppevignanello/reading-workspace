import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/local_content.dart';
import '../l10n/app_localizations.dart';
import 'reader_text.dart';

typedef ReaderLink = ({int start, int end, Uri uri});

/// Project source code points through reflow and page fragmentation.
List<ReaderLink> readerLinks(
  Map passage,
  ReaderText display,
  int start,
  int end,
) {
  final links = <ReaderLink>[];
  var cursor = 0;
  for (final link in passage['links'] as List? ?? []) {
    final uri = Uri.tryParse('${link['url']}');
    if (uri == null || !LocalContent.supportedUrl(uri)) continue;
    int? from = link['start'] as int?, to = link['end'] as int?;
    if (from == null || to == null) {
      // Old saved passages have labels only. Resolve in source order without writes.
      final label = '${link['text']}'.trim();
      if (label.isEmpty) continue;
      final index = display.source.indexOf(label, cursor);
      if (index < 0) continue;
      cursor = index + label.length;
      from = display.source.substring(0, index).runes.length;
      to = from + label.runes.length;
    }
    final range = display.displayRange(from, to);
    if (range == null) continue;
    final left = (range.start - start).clamp(0, end - start);
    final right = (range.end - start).clamp(0, end - start);
    if (right > left) links.add((start: left, end: right, uri: uri));
  }
  return links;
}

Future<void> openReaderLink(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Report native opening failure while retaining the cached reader.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr(context, 'Could not open this link.'))),
    );
  }
}
