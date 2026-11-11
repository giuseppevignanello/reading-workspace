import '../l10n/app_localizations.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/speech_text.dart';
import 'reader_annotations.dart';
import 'reader_text.dart';

/// Transient UTF-16 display ranges. These are never persisted as source locators.
List<SourceTextRange> guidedRanges(
  ReaderText display, {
  required bool lines,
  required TextPainter painter,
}) {
  if (!lines) {
    return [
      for (final s in speechChunks('', display))
        (start: s.displayStart, end: s.displayEnd),
    ];
  }
  final result = <SourceTextRange>[];
  for (final line in painter.computeLineMetrics()) {
    final boundary = painter.getLineBoundary(
      painter.getPositionForOffset(
        Offset(line.left + line.width / 2, line.baseline),
      ),
    );
    var start = boundary.start, end = boundary.end;
    while (start < end && display.text[start].trim().isEmpty) {
      start++;
    }
    while (end > start && display.text[end - 1].trim().isEmpty) {
      end--;
    }
    if (end > start && (result.isEmpty || result.last.start != start)) {
      result.add((start: start, end: end));
    }
  }
  return result;
}

class GuidedReader extends StatefulWidget {
  final List<Map<String, dynamic>> passages;
  final ReaderText Function(Map<String, dynamic>) display;
  final TextStyle Function(Map<String, dynamic>) style;
  final Widget Function(Map<String, dynamic>, ReaderText, SourceTextRange)
  textBuilder;
  final Object? displayRevision;
  final TextAlign textAlign;
  final String? initialPassage;
  final double initialFraction;
  final bool lines;
  final int wordsPerMinute;
  final ValueChanged<bool> onLines;
  final ValueChanged<int> onSpeed;
  final VoidCallback onPlay;
  final void Function(String, double) onPosition;
  const GuidedReader({
    super.key,
    required this.passages,
    required this.display,
    required this.style,
    required this.textBuilder,
    this.displayRevision,
    this.textAlign = TextAlign.left,
    this.initialPassage,
    this.initialFraction = 0,
    required this.lines,
    required this.wordsPerMinute,
    required this.onLines,
    required this.onSpeed,
    required this.onPlay,
    required this.onPosition,
  });
  @override
  State<GuidedReader> createState() => GuidedReaderState();
}

class GuidedReaderState extends State<GuidedReader>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  Timer? _timer;
  bool _playing = false;
  int _passage = 0, _unit = 0;
  double _fraction = 0, _width = 1, _viewport = 0;
  Object? _signature;
  ReaderText _display = ReaderText('');
  List<SourceTextRange> _units = [];
  TextStyle _style = const TextStyle();
  TextScaler _scaler = TextScaler.noScaling;
  TextDirection _direction = TextDirection.ltr;
  bool get _hasUnit => _units.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seek(widget.initialPassage, widget.initialFraction);
  }

  void _load(int index, double fraction) {
    _passage = index;
    _fraction = fraction.clamp(0, 1);
    _display = widget.display(widget.passages[index]);
    _signature = null;
    _units = [];
  }

  void _seek(String? id, double fraction) {
    if (widget.passages.isEmpty) return;
    final index = widget.passages.indexWhere((p) => p['id'] == id);
    _load(index < 0 ? 0 : index, fraction);
  }

  TextPainter _painter() => TextPainter(
    textAlign: widget.textAlign,
    text: TextSpan(text: _display.text, style: _style),
    textDirection: _direction,
    textScaler: _scaler,
  )..layout(maxWidth: _width);

  void _measure() {
    if (widget.passages.isEmpty) return;
    _style = DefaultTextStyle.of(context).style
        .merge(widget.style(widget.passages[_passage]));
    final painter = _painter();
    _units = guidedRanges(_display, lines: widget.lines, painter: painter);
    painter.dispose();
    _unit = _units.indexWhere((u) => u.end > _fraction * _display.text.length);
    if (_unit < 0) _unit = (_units.length - 1).clamp(0, _units.length);
  }

  void _report() {
    if (!_hasUnit) return;
    _fraction = _units[_unit].start / _display.text.length;
    widget.onPosition(widget.passages[_passage]['id'] as String, _fraction);
  }

  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasUnit || !_scroll.hasClients) return;
      final painter = _painter();
      final boxes = painter.getBoxesForSelection(
        TextSelection(
          baseOffset: _units[_unit].start,
          extentOffset: _units[_unit].end,
        ),
      );
      painter.dispose();
      if (boxes.isNotEmpty) {
        _scroll.jumpTo(
          (boxes.first.top - _viewport / 3).clamp(
            0,
            _scroll.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  void jumpToPassage(String id, {double fraction = 0}) {
    pause();
    setState(() => _seek(id, fraction));
  }

  bool _move(int direction) {
    if (!_hasUnit) return false;
    if (_unit + direction >= 0 && _unit + direction < _units.length) {
      _unit += direction;
      return true;
    }
    final oldPassage = _passage, oldFraction = _fraction;
    var index = _passage + direction;
    while (index >= 0 && index < widget.passages.length) {
      _load(index, direction > 0 ? 0 : 1);
      _measure();
      if (_hasUnit) return true;
      index += direction;
    }
    _load(oldPassage, oldFraction);
    _measure();
    return false;
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    if (mounted && _playing) setState(() => _playing = false);
  }

  void _schedule() {
    _timer?.cancel();
    if (!_playing || !_hasUnit) return;
    final unit = _units[_unit];
    final words = RegExp(
      r'\S+',
      unicode: true,
    ).allMatches(_display.text.substring(unit.start, unit.end)).length;
    _timer = Timer(
      Duration(
        milliseconds: math.max(
          200,
          (60000 * words / widget.wordsPerMinute).round(),
        ),
      ),
      () {
        if (!mounted) return;
        final moved = _move(1);
        setState(() {
          if (!moved) _playing = false;
        });
        _report();
        _follow();
        _schedule();
      },
    );
  }

  void _step(int direction) {
    pause();
    setState(() => _move(direction));
    _report();
    _follow();
  }

  @override
  void didUpdateWidget(GuidedReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines ||
        oldWidget.displayRevision != widget.displayRevision) {
      pause();
      if (widget.passages.isNotEmpty) _load(_passage, _fraction);
    }
    if (oldWidget.wordsPerMinute != widget.wordsPerMinute) _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            _viewport = constraints.maxHeight;
            _width =
                (constraints.maxWidth.clamp(0, 850) -
                        40 -
                        ReaderAnnotations.gutter)
                    .clamp(1, double.infinity);
            _scaler = MediaQuery.textScalerOf(context);
            _direction = Directionality.of(context);
            final signature = Object.hash(
              widget.textAlign,
              _width,
              _scaler,
              _direction,
              widget.lines,
              widget.displayRevision,
              _passage,
              widget.passages.isEmpty
                  ? null
                  : widget.style(widget.passages[_passage]),
              DefaultTextStyle.of(context).style,
            );
            if (_signature != signature) {
              // Layout changes remap the same approximate display position and pause.
              if (_signature != null) {
                _timer?.cancel();
                _playing = false;
              }
              _measure();
              while (!_hasUnit && _passage + 1 < widget.passages.length) {
                _load(_passage + 1, 0);
                _measure();
              }
              _signature = Object.hash(
                widget.textAlign,
                _width,
                _scaler,
                _direction,
                widget.lines,
                widget.displayRevision,
                _passage,
                widget.passages.isEmpty
                    ? null
                    : widget.style(widget.passages[_passage]),
                DefaultTextStyle.of(context).style,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _report();
                  setState(() {});
                }
              });
              _follow();
            }
            return NotificationListener<ScrollStartNotification>(
              onNotification: (n) {
                if (n.dragDetails != null) pause();
                return false;
              },
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: SizedBox(
                    width: _width + ReaderAnnotations.gutter,
                    child: !_hasUnit
                        ? Text(tr(context, "No extracted text available."))
                        : widget.textBuilder(
                            widget.passages[_passage],
                            _display,
                            _units[_unit],
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 80, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: tr(context, "Previous guided segment"),
                    onPressed: !_hasUnit ? null : () => _step(-1),
                    icon: const Icon(Icons.skip_previous),
                  ),
                  IconButton(
                    tooltip: _playing
                        ? tr(context, "Pause guided reading")
                        : tr(context, "Start guided reading"),
                    onPressed: !_hasUnit
                        ? null
                        : () {
                            if (_playing) {
                              pause();
                            } else {
                              widget.onPlay();
                              setState(() => _playing = true);
                              _report();
                              _schedule();
                            }
                          },
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    tooltip: tr(context, "Next guided segment"),
                    onPressed: !_hasUnit ? null : () => _step(1),
                    icon: const Icon(Icons.skip_next),
                  ),
                  DropdownButton<bool>(
                    value: widget.lines,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: false,
                        child: Text(tr(context, "Sentences")),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Text(tr(context, "Lines")),
                      ),
                    ],
                    onChanged: (value) {
                      pause();
                      widget.onLines(value!);
                    },
                  ),
                ],
              ),
              Text(tr(context, "{v0} words/min", [widget.wordsPerMinute])),
              Slider(
                label: tr(context, "Guided words per minute"),
                min: 100,
                max: 1000,
                divisions: 36,
                value: widget.wordsPerMinute.toDouble(),
                onChanged: (v) => widget.onSpeed(v.round()),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
