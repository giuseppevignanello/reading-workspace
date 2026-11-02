import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import '../data/local_content.dart';

/// Saved raster bytes only: opening a reader never fetches remote media.
class PassageMedia extends StatelessWidget {
  final Map<String, dynamic> passage;
  const PassageMedia(this.passage, {super.key});

  static bool available(Map<String, dynamic> passage) =>
      (passage['images'] as List? ?? []).isNotEmpty;

  Widget image(BuildContext context, Map image) {
    final alt = image['alt'] as String? ?? '';
    Widget fallback() => Padding(
      padding: const EdgeInsets.all(8),
      child: Text(alt.isEmpty ? tr(context, "Image unavailable offline") : alt),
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
          semanticLabel: alt.isEmpty ? tr(context, "Article image") : alt,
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
      for (final item in passage['images'] as List? ?? [])
        image(context, item as Map),
    ],
  );
}
