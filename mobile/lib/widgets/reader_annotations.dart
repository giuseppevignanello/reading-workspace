import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import 'reader_links.dart';

import 'reader_text.dart';
import '../data/highlight_color.dart';

class ReaderAnnotation {
  final int start, end;
  final Map<String, dynamic>? note;
  final HighlightColor color;
  const ReaderAnnotation(
    this.start,
    this.end, {
    this.note,
    this.color = HighlightColor.yellow,
  });
}

/// Marks never become part of selectable text or affect source offsets.
class ReaderAnnotations extends StatefulWidget {
  static const gutter = 32.0;
  final List<ReaderLink> links;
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
    this.links = const [],
    this.searchRange,
    this.focusRange,
  });

  @override
  State<ReaderAnnotations> createState() => _ReaderAnnotationsState();
}

class _ReaderAnnotationsState extends State<ReaderAnnotations> {
  final _recognizers = <TapGestureRecognizer>[];
  void clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    clearRecognizers();
    super.dispose();
  }

  ReaderLink? linkAt(int start, int end) =>
      widget.links.where((l) => l.start < end && l.end > start).firstOrNull;
  TapGestureRecognizer? linkRecognizer(int start, int end) {
    final link = linkAt(start, end);
    if (link == null) return null;
    final recognizer = TapGestureRecognizer()
      ..onTap = () => openExternalLink(context, link.uri);
    _recognizers.add(recognizer);
    return recognizer;
  }

  TextStyle? linkStyle(
    BuildContext context,
    int start,
    int end,
    TextStyle? base,
  ) => linkAt(start, end) == null
      ? base
      : (base ?? const TextStyle()).copyWith(
          color: base?.color ?? Theme.of(context).colorScheme.primary,
          decoration: TextDecoration.underline,
        );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      clearRecognizers();
      final text = widget.selectable.data!;
      final markerColor = Theme.of(context).brightness == Brightness.dark
          ? const Color(0xffffd166)
          : const Color(0xff9c4c00);
      final boundaries = <int>{0, text.length};
      for (final a in widget.annotations) {
        boundaries.addAll([a.start, a.end]);
      }
      if (widget.searchRange != null) {
        boundaries.addAll([widget.searchRange!.start, widget.searchRange!.end]);
      }
      if (widget.focusRange != null) {
        boundaries.addAll([widget.focusRange!.start, widget.focusRange!.end]);
      }
      for (final link in widget.links) {
        boundaries.addAll([link.start, link.end]);
      }
      final sorted = boundaries.toList()..sort();
      final span = TextSpan(
        children: [
          for (var i = 0; i < sorted.length - 1; i++)
            TextSpan(
              text: text.substring(sorted[i], sorted[i + 1]),
              recognizer: linkRecognizer(sorted[i], sorted[i + 1]),
              style: linkStyle(
                context,
                sorted[i],
                sorted[i + 1],
                widget.focusRange != null &&
                        widget.focusRange!.start < sorted[i + 1] &&
                        widget.focusRange!.end > sorted[i]
                    ? TextStyle(
                        backgroundColor:
                            Theme.of(context).brightness == Brightness.dark
                            ? ReaderAnnotations.focusDark
                            : ReaderAnnotations.focusLight,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : const Color(0xff082f49),
                      )
                    : (widget.searchRange != null &&
                          widget.searchRange!.start < sorted[i + 1] &&
                          widget.searchRange!.end > sorted[i])
                    ? const TextStyle(
                        backgroundColor: Color(0xffffd966),
                        color: Colors.black,
                      )
                    : widget.annotations.any(
                        (a) =>
                            a.note == null &&
                            a.start < sorted[i + 1] &&
                            a.end > sorted[i],
                      )
                    ? TextStyle(
                        backgroundColor: Color(
                          widget.annotations
                              .lastWhere(
                                (a) =>
                                    a.note == null &&
                                    a.start < sorted[i + 1] &&
                                    a.end > sorted[i],
                              )
                              .color
                              .argb,
                        ),
                        color: Colors.black,
                      )
                    : null,
              ),
            ),
        ],
      );
      final content =
          widget.links.isEmpty &&
              widget.annotations.isEmpty &&
              widget.searchRange == null &&
              widget.focusRange == null
          ? widget.selectable
          : SelectableText.rich(
              span,
              textAlign: widget.selectable.textAlign,
              style: widget.selectable.style,
              onSelectionChanged: widget.selectable.onSelectionChanged,
              contextMenuBuilder: widget.selectable.contextMenuBuilder,
            );
      final groups = <({double top, List<Map<String, dynamic>> notes})>[];
      final noted = widget.annotations.where((a) => a.note != null).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      if (noted.isNotEmpty) {
        final painter =
            TextPainter(
              textAlign: widget.selectable.textAlign ?? TextAlign.start,
              text: TextSpan(
                text: text,
                style: DefaultTextStyle.of(context).style
                    .merge(widget.selectable.style),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(
              maxWidth: (constraints.maxWidth - ReaderAnnotations.gutter).clamp(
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
            padding: const EdgeInsets.only(right: ReaderAnnotations.gutter),
            child: SizedBox(width: double.infinity, child: content),
          ),
          for (final group in groups)
            Positioned(
              right: 0,
              top: group.top,
              width: 28,
              height: 28,
              child: group.notes.length == 1
                  ? IconButton(
                      tooltip: tr(context, "Open note"),
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      onPressed: () => widget.onOpenNote(group.notes.single),
                      icon: Icon(Icons.comment, color: markerColor),
                    )
                  : PopupMenuButton<Map<String, dynamic>>(
                      tooltip: tr(context, "Open {v0} notes", [
                        group.notes.length,
                      ]),
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: Icon(Icons.forum, color: markerColor),
                      onSelected: widget.onOpenNote,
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
