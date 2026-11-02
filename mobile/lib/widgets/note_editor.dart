import '../l10n/app_localizations.dart';

import 'dart:async';

import '../audio/dictation_dialog.dart';
import '../audio/native_speech.dart';
import '../audio/speech_copy.dart';

import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:markdown_quill/markdown_quill.dart' as mq;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum NoteStyle { bold, italic, strike, code, heading, bullet, numbered, quote }

String literalNoteText(String value) => value.replaceAllMapped(
  RegExp(r'&(lt|gt|amp|quot|apos|#39);'),
  (m) => {
    '&lt;': '<',
    '&gt;': '>',
    '&amp;': '&',
    '&quot;': '"',
    '&apos;': "'",
    '&#39;': "'",
  }[m[0]]!,
);

List<InlineSpan> noteInline(String text, [int depth = 0]) {
  if (depth > 8) return [TextSpan(text: text)];
  final pattern = RegExp(
    r'\\([\\`*{}\[\]()#+.!_<>~\-])|\*\*\*(.+?)\*\*\*|\*\*(.+?)\*\*|~~(.+?)~~|`([^`]+)`|\*([^*]+)\*|_([^_]+)_',
  );
  final spans = <InlineSpan>[];
  var offset = 0;
  for (final m in pattern.allMatches(text)) {
    spans.add(TextSpan(text: literalNoteText(text.substring(offset, m.start))));
    if (m[1] != null) {
      spans.add(TextSpan(text: m[1]));
    } else {
      final code = m[5];
      spans.add(
        TextSpan(
          style: TextStyle(
            fontWeight: m[2] != null || m[3] != null ? FontWeight.bold : null,
            fontStyle: m[2] != null || m[6] != null || m[7] != null
                ? FontStyle.italic
                : null,
            decoration: m[4] != null ? TextDecoration.lineThrough : null,
            fontFamily: code != null ? 'monospace' : null,
          ),
          children: code != null
              ? [TextSpan(text: code)]
              : noteInline(m[2] ?? m[3] ?? m[4] ?? m[6] ?? m[7]!, depth + 1),
        ),
      );
    }
    offset = m.end;
  }
  spans.add(TextSpan(text: literalNoteText(text.substring(offset))));
  return spans;
}

String noteSummary(String body) => String.fromCharCodes(
  body
      .split('\n')
      .map((line) {
        final text = line.replaceFirst(
          RegExp(r'^(#{1,3} |[-] |\d+\. |> )'),
          '',
        );
        return TextSpan(children: noteInline(text)).toPlainText();
      })
      .join(' ')
      .runes
      .take(60),
);

q.Document noteDocument(String body) {
  final operations = <Map<String, dynamic>>[];
  void insertSpans(List<InlineSpan> spans, Map<String, dynamic> inherited) {
    for (final span in spans.whereType<TextSpan>()) {
      final attrs = <String, dynamic>{
        ...inherited,
        if (span.style?.fontWeight == FontWeight.bold) 'bold': true,
        if (span.style?.fontStyle == FontStyle.italic) 'italic': true,
        if (span.style?.decoration == TextDecoration.lineThrough)
          'strike': true,
        if (span.style?.fontFamily == 'monospace') 'code': true,
      };
      if (span.text?.isNotEmpty == true) {
        operations.add({
          'insert': span.text!,
          if (attrs.isNotEmpty) 'attributes': attrs,
        });
      }
      if (span.children != null) insertSpans(span.children!, attrs);
    }
  }

  for (final line in body.split('\n')) {
    final heading = RegExp(r'^(#{1,3}) (.*)$').firstMatch(line);
    final list = RegExp(r'^(- |\d+\. )(.*)$').firstMatch(line);
    final quote = line.startsWith('> ');
    final text = heading?[2] ?? list?[2] ?? (quote ? line.substring(2) : line);
    insertSpans(noteInline(text), {});
    final attrs = <String, dynamic>{
      if (heading != null) 'header': heading[1]!.length,
      if (list != null) 'list': list[1] == '- ' ? 'bullet' : 'ordered',
      if (quote) 'blockquote': true,
    };
    operations.add({'insert': '\n', if (attrs.isNotEmpty) 'attributes': attrs});
  }
  return q.Document.fromJson(operations);
}

/// A small portable Markdown subset. HTML and URLs are always literal text.
class NoteBody extends StatelessWidget {
  final String body;
  const NoteBody(this.body, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: body.split('\n').map((line) {
      final heading = RegExp(r'^(#{1,3}) (.*)$').firstMatch(line);
      final list = RegExp(r'^(- |\d+\. )(.*)$').firstMatch(line);
      final quote = line.startsWith('> ');
      final text =
          heading?[2] ?? list?[2] ?? (quote ? line.substring(2) : line);
      final content = Text.rich(
        TextSpan(children: noteInline(text.isEmpty ? '\n' : text)),
        style: heading == null
            ? null
            : TextStyle(
                fontSize: [22.0, 20.0, 18.0][heading[1]!.length - 1],
                fontWeight: FontWeight.bold,
              ),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: heading != null
            ? Semantics(header: true, child: content)
            : list != null
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(list[1] == '- ' ? '• ' : list[1]!),
                  Expanded(child: content),
                ],
              )
            : quote
            ? Container(
                padding: const EdgeInsets.only(left: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(color: Color(0xff879a79), width: 3),
                  ),
                ),
                child: content,
              )
            : content,
      );
    }).toList(),
  );
}

class NoteTextEditor extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled, expands;
  // Resizing Scaffold bodies remove their consumed MediaQuery keyboard inset.
  final bool? keyboardVisible;
  final Future<void> Function()? beforeDictation;
  final SpeechTransport? speechTransport;
  const NoteTextEditor({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.expands = false,
    this.keyboardVisible,
    this.beforeDictation,
    this.speechTransport,
  });
  @override
  State<NoteTextEditor> createState() => _NoteTextEditorState();
}

class _NoteTextEditorState extends State<NoteTextEditor> {
  final focus = FocusNode();
  final scroll = ScrollController();
  late q.QuillController rich;
  StreamSubscription? changes;
  late String lastBody;
  bool updating = false;
  bool dictationOpen = false;
  @override
  void initState() {
    super.initState();
    lastBody = widget.controller.text;
    // ignore: experimental_member_use
    rich = q.QuillController(
      document: noteDocument(lastBody),
      selection: const TextSelection.collapsed(offset: 0),
      readOnly: !widget.enabled,
      // Rich clipboard embeds are intentionally outside the portable note format.
      // ignore: experimental_member_use
      config: const q.QuillControllerConfig(
        // ignore: experimental_member_use
        clipboardConfig: q.QuillClipboardConfig(enableExternalRichPaste: false),
      ),
    );
    watchDocument();
    rich.addListener(redraw);
    widget.controller.addListener(readExternal);
  }

  void redraw() {
    if (mounted) setState(() {});
  }

  void watchDocument() {
    changes?.cancel();
    changes = rich.document.changes.listen((event) {
      if (updating) return;
      final body = rich.document.toPlainText() == '\n'
          ? ''
          : mq.DeltaToMarkdown()
                .convert(rich.document.toDelta())
                .replaceFirst(RegExp(r'\n+$'), '');
      if (body == lastBody) return;
      lastBody = body;
      updating = true;
      widget.controller.text = body;
      updating = false;
    });
  }

  void readExternal() {
    if (updating || widget.controller.text == lastBody) return;
    lastBody = widget.controller.text;
    updating = true;
    final previous = rich.document;
    changes?.cancel();
    rich.toggledStyle = q.Style();
    rich.document = noteDocument(lastBody);
    previous.close();
    rich.updateSelection(
      const TextSelection.collapsed(offset: 0),
      q.ChangeSource.local,
    );
    watchDocument();
    updating = false;
  }

  @override
  void didUpdateWidget(covariant NoteTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(readExternal);
      widget.controller.addListener(readExternal);
      readExternal();
    }
    rich.readOnly = !widget.enabled;
  }

  @override
  void dispose() {
    changes?.cancel();
    widget.controller.removeListener(readExternal);
    rich.removeListener(redraw);
    rich.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> dictate() async {
    if (!widget.enabled || dictationOpen) return;
    setState(() {
      dictationOpen = true;
    });
    try {
      await widget.beforeDictation?.call();
    } catch (_) {
      if (mounted) {
        setState(() {
          dictationOpen = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final document = rich.document;
    final selection = rich.selection;
    final target = widget.controller;
    String? value;
    try {
      value = await dictateNote(context, transport: widget.speechTransport);
    } finally {
      if (mounted) {
        setState(() {
          dictationOpen = false;
        });
      }
    }
    if (!mounted ||
        !widget.enabled ||
        value == null ||
        target != widget.controller ||
        document != rich.document) {
      return;
    }
    // Insert plain text into the visual document, preserving surrounding marks,
    // selection and editor undo. The existing explicit-save path is unchanged.
    final start = selection.isValid
        ? selection.start.clamp(0, document.length - 1)
        : document.length - 1;
    final end = selection.isValid
        ? selection.end.clamp(start, document.length - 1)
        : start;
    rich.replaceText(
      start,
      end - start,
      value,
      TextSelection.collapsed(offset: start + value.length),
    );
    focus.requestFocus();
  }

  q.Attribute attribute(NoteStyle style) => switch (style) {
    NoteStyle.bold => q.Attribute.bold,
    NoteStyle.italic => q.Attribute.italic,
    NoteStyle.strike => q.Attribute.strikeThrough,
    NoteStyle.code => q.Attribute.inlineCode,
    NoteStyle.heading => q.Attribute.h2,
    NoteStyle.bullet => q.Attribute.ul,
    NoteStyle.numbered => q.Attribute.ol,
    NoteStyle.quote => q.Attribute.blockQuote,
  };
  void apply(NoteStyle style) {
    if (!widget.enabled) return;
    final attr = attribute(style);
    final active =
        rich.getSelectionStyle().attributes[attr.key]?.value == attr.value;
    rich.formatSelection(active ? q.Attribute.clone(attr, null) : attr);
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final plain = rich.document.toPlainText().trim();
    final words = plain.isEmpty ? 0 : plain.split(RegExp(r'\s+')).length;
    final tools = <(NoteStyle, String, String)>[
      (NoteStyle.bold, tr(context, "Bold"), 'B'),
      (NoteStyle.italic, tr(context, "Italic"), 'I'),
      (NoteStyle.strike, tr(context, "Strikethrough"), 'S̶'),
      (NoteStyle.code, tr(context, "Inline code"), '<>'),
      (NoteStyle.heading, tr(context, "Heading"), 'H'),
      (NoteStyle.bullet, tr(context, "Bullet list"), '•'),
      (NoteStyle.numbered, tr(context, "Numbered list"), '1.'),
      (NoteStyle.quote, tr(context, "Quote"), '❝'),
    ];
    final editor = Semantics(
      label: widget.label,
      textField: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: q.QuillEditor(
          controller: rich,
          focusNode: focus,
          scrollController: scroll,
          config: q.QuillEditorConfig(
            expands: true,
            padding: const EdgeInsets.all(16),
            scrollBottomInset: 24,
            placeholder: tr(context, "Write your note…"),
            onLaunchUrl: ignoreNoteUrl,
          ),
        ),
      ),
    );
    return Localizations.override(
      context: context,
      delegates: const [q.FlutterQuillLocalizations.delegate],
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
              apply(NoteStyle.bold),
          const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
              apply(NoteStyle.bold),
          const SingleActivator(LogicalKeyboardKey.keyI, control: true): () =>
              apply(NoteStyle.italic),
          const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
              apply(NoteStyle.italic),
        },
        child: Column(
          mainAxisSize: widget.expands ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Text(
                  tr(context, '{v0} words', [words]),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                if (widget.keyboardVisible ??
                    (MediaQuery.viewInsetsOf(context).bottom > 0))
                  IconButton(
                    tooltip: tr(context, 'Hide keyboard'),
                    onPressed: () => focus.unfocus(),
                    icon: const Icon(Icons.keyboard_hide_outlined),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final tool in tools)
                      Tooltip(
                        message: tool.$2,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(40, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            backgroundColor:
                                rich
                                        .getSelectionStyle()
                                        .attributes[attribute(tool.$1).key]
                                        ?.value ==
                                    attribute(tool.$1).value
                                ? Theme.of(context)
                                      .colorScheme
                                      .secondaryContainer
                                : null,
                          ),
                          onPressed: widget.enabled
                              ? () => apply(tool.$1)
                              : null,
                          child: Text(
                            tool.$3,
                            semanticsLabel: tool.$2,
                            style: TextStyle(
                              fontWeight: tool.$1 == NoteStyle.bold
                                  ? FontWeight.bold
                                  : null,
                              fontStyle: tool.$1 == NoteStyle.italic
                                  ? FontStyle.italic
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: SpeechCopy().text('dictate'),
                      onPressed: widget.enabled && !dictationOpen
                          ? dictate
                          : null,
                      icon: const Icon(Icons.mic_none),
                    ),
                    IconButton(
                      tooltip: tr(context, "Undo"),
                      onPressed: widget.enabled && rich.hasUndo
                          ? rich.undo
                          : null,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: tr(context, "Redo"),
                      onPressed: widget.enabled && rich.hasRedo
                          ? rich.redo
                          : null,
                      icon: const Icon(Icons.redo),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (widget.expands)
              Expanded(child: editor)
            else
              SizedBox(height: 260, child: editor),
          ],
        ),
      ),
    );
  }
}

void ignoreNoteUrl(String url) {}
