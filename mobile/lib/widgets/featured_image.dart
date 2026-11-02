import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'passage_media.dart';

/// Stored artwork only. Never loads the remote src when opening the library.
class FeaturedImage extends StatelessWidget {
  final Map document;
  final double height;
  const FeaturedImage(this.document, {super.key, this.height = 160});
  @override
  Widget build(BuildContext context) {
    final image = document['featured_image'];
    if (image is! Map || image['data'] == null) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: PassageMedia(const {}).image(context, image),
      ),
    );
  }
}

Future<void> chooseFeaturedImage(
  BuildContext context,
  WorkspaceRepository repo,
  int id,
) async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
    );
    if (file?.path == null) return;
    final source = File(file!.path!);
    if (await source.length() > 2 * 1024 * 1024) {
      throw const FormatException('Images must be at most 2 MiB.');
    }
    await repo.setFeaturedImage(
      id,
      await source.readAsBytes(),
      file.path!.split(Platform.pathSeparator).last,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }
}
