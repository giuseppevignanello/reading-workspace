import 'package:flutter/material.dart';

import 'reader_text.dart';

class ReaderAnnotation {
  final int start, end;
  final Map<String, dynamic>? note;
  const ReaderAnnotation(this.start, this.end, {this.note});
}

/// Marks never become part of selectable text or affect source offsets.
class ReaderAnnotations extends StatelessWidget {
  static const gutter = 32.0;
  final SelectableText selectable;
  final List<ReaderAnnotation> annotations;
  final SourceTextRange? searchRange;
  final SourceTextRange? focusRange;
  static const focusLight = Color(0xffb3e5fc);
  static const focusDark = Color(0xff075985);
  final void Function(Map<String, dynamic>) onOpenNote;

  const ReaderAnnotations({
    super.key,
    required this.selectable,
    required this.annotations,
    required this.onOpenNote,
    this.searchRange,
    this.focusRange,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final text = selectable.data!;
      final markerColor = Theme.of(context).brightness == Brightness.dark
          ? const Color(0xffffd166)
          : const Color(0xff9c4c00);
      final boundaries = <int>{0, text.length};
      for (final a in annotations) {
        boundaries.addAll([a.start, a.end]);
      }
      if (searchRange != null) {
        boundaries.addAll([searchRange!.start, searchRange!.end]);
      }
      if (focusRange != null) {
        boundaries.addAll([focusRange!.start, focusRange!.end]);
      }
      final sorted = boundaries.toList()..sort();
      final span = TextSpan(
        children: [
          for (var i = 0; i < sorted.length - 1; i++)
            TextSpan(
              text: text.substring(sorted[i], sorted[i + 1]),
              style:
                  focusRange != null &&
                      focusRange!.start < sorted[i + 1] &&
                      focusRange!.end > sorted[i]
                  ? TextStyle(
                      backgroundColor:
                          Theme.of(context).brightness == Brightness.dark
                          ? focusDark
                          : focusLight,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : const Color(0xff082f49),
                    )
                  : annotations.any(
                          (a) =>
                              a.note == null &&
                              a.start < sorted[i + 1] &&
                              a.end > sorted[i],
                        ) ||
                        (searchRange != null &&
                            searchRange!.start < sorted[i + 1] &&
                            searchRange!.end > sorted[i])
                  ? const TextStyle(
                      backgroundColor: Color(0xffffd966),
                      color: Colors.black,
                    )
                  : null,
            ),
        ],
      );
      final content =
          annotations.isEmpty && searchRange == null && focusRange == null
          ? selectable
          : SelectableText.rich(
              span,
              style: selectable.style,
              onSelectionChanged: selectable.onSelectionChanged,
              contextMenuBuilder: selectable.contextMenuBuilder,
            );
      final groups = <({double top, List<Map<String, dynamic>> notes})>[];
      final noted = annotations.where((a) => a.note != null).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      if (noted.isNotEmpty) {
        final painter =
            TextPainter(
              text: TextSpan(
                text: text,
                style: DefaultTextStyle.of(context).style
                    .merge(selectable.style),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(
              maxWidth: (constraints.maxWidth - gutter).clamp(
                1,
                double.infinity,
              ),
            );
        for (final a in noted) {
          final boxes = painter.getBoxesForSelection(
            TextSelection(baseOffset: a.start, extentOffset: a.end),
          );
          if (boxes.isEmpty) continue;
          final top = boxes.first.top.clamp(0.0, double.infinity);
          if (groups.isNotEmpty && top < groups.last.top + 28) {
            groups.last.notes.add(a.note!);
          } else {
            groups.add((top: top, notes: [a.note!]));
          }
        }
        painter.dispose();
      }
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: gutter),
            child: content,
          ),
          for (final group in groups)
            Positioned(
              right: 0,
              top: group.top,
              width: 28,
              height: 28,
              child: group.notes.length == 1
                  ? IconButton(
                      tooltip: 'Open note',
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      onPressed: () => onOpenNote(group.notes.single),
                      icon: Icon(Icons.comment, color: markerColor),
                    )
                  : PopupMenuButton<Map<String, dynamic>>(
                      tooltip: 'Open ${group.notes.length} notes',
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: Icon(Icons.forum, color: markerColor),
                      onSelected: onOpenNote,
                      itemBuilder: (_) => [
                        for (final note in group.notes)
                          PopupMenuItem(
                            value: note,
                            child: Text(
                              note['body'] as String,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
            ),
        ],
      );
    },
  );
}
