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
    label: const Text('See reference'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final uri = Uri.tryParse(reference['original_url'] as String? ?? '');
        final external =
            uri != null &&
            ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty;
        return AlertDialog(
          title: Text(reference['title'] as String? ?? 'Source reference'),
          content: SingleChildScrollView(
            child: Text(
              reference['quoted_text'] as String? ??
                  'The original quotation is available in the linked source.',
            ),
          ),
          actions: [
            if (onOpenSource != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  onOpenSource!();
                },
                child: const Text('Go to passage'),
              ),
            if (external)
              TextButton(
                onPressed: () =>
                    launchUrl(uri, mode: LaunchMode.externalApplication),
                child: const Text('Open original'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close reference'),
            ),
          ],
        );
      },
    ),
  );
}
