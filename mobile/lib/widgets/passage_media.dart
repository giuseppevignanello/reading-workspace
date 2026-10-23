import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/local_content.dart';

/// Saved raster bytes only: opening a reader never fetches remote media.
class PassageMedia extends StatelessWidget {
  final Map<String, dynamic> passage;
  const PassageMedia(this.passage, {super.key});

  static bool available(Map<String, dynamic> passage) =>
      (passage['links'] as List? ?? []).isNotEmpty ||
      (passage['images'] as List? ?? []).isNotEmpty;

  Widget image(Map image) {
    final alt = image['alt'] as String? ?? '';
    Widget fallback() => Padding(
      padding: const EdgeInsets.all(8),
      child: Text(alt.isEmpty ? 'Image unavailable offline' : alt),
    );
    try {
      final data = Uri.parse(image['data'] as String? ?? '').data;
      if (data == null ||
          ![
            'image/png',
            'image/jpeg',
            'image/gif',
            'image/webp',
          ].contains(data.mimeType)) {
        return fallback();
      }
      final bytes = data.contentAsBytes();
      if (bytes.length > LocalContent.imageLimit) return fallback();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Image.memory(
          bytes,
          semanticLabel: alt.isEmpty ? 'Article image' : alt,
          cacheWidth: 1200,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    } on FormatException {
      return fallback();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final item in passage['images'] as List? ?? []) image(item as Map),
      for (final link in passage['links'] as List? ?? [])
        if (Uri.tryParse('${link['url']}') case final Uri uri
            when LocalContent.supportedUrl(uri))
          TextButton.icon(
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(
              '${link['text']}'.trim().isEmpty
                  ? uri.toString()
                  : '${link['text']}',
            ),
            onPressed: () async {
              try {
                final opened = await launchUrl(
                  uri,
                  mode: LaunchMode.externalApplication,
                );
                if (opened || !context.mounted) return;
              } catch (_) {
                if (!context.mounted) return;
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not open this link.')),
                );
              }
            },
          ),
    ],
  );
}
