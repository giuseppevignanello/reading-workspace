import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Provenance is available on demand, never inserted into the note/document body.
class NoteReferenceButton extends StatelessWidget {
  final Map<String, dynamic> reference;
  final VoidCallback? onOpenSource;
  const NoteReferenceButton({
    super.key,
    required this.reference,
    this.onOpenSource,
  });

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.link, size: 16),
    label: Text(tr(context, "See reference")),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) {
        final uri = Uri.tryParse(reference['original_url'] as String? ?? '');
        final external =
            uri != null &&
            ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty;
        return AlertDialog(
          title: Text(
            reference['title'] as String? ?? tr(context, "Source reference"),
          ),
          content: SingleChildScrollView(
            child: Text(
              reference['kind'] == 'external'
                  ? [
                          reference['author'],
                          reference['citation'],
                          reference['location'],
                        ]
                        .where((v) => v != null && v.toString().isNotEmpty)
                        .join('\n')
                  : reference['quoted_text'] as String? ??
                        tr(
                          context,
                          "The original quotation is available in the linked source.",
                        ),
            ),
          ),
          actions: [
            if (onOpenSource != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  onOpenSource!();
                },
                child: Text(
                  tr(
                    context,
                    reference['kind'] == 'external'
                        ? "Open notebook"
                        : "Go to passage",
                  ),
                ),
              ),
            if (external)
              TextButton(
                onPressed: () =>
                    launchUrl(uri, mode: LaunchMode.externalApplication),
                child: Text(tr(context, "Open original")),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr(context, "Close reference")),
            ),
          ],
        );
      },
    ),
  );
}
