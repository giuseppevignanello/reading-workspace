import '../l10n/app_localizations.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'reader_text.dart';

/// Display-only tokens with UTF-16 offsets, matching existing reader fractions.
class SpeedWord {
  final String text;
  final int start, end;
  const SpeedWord(this.text, this.start, this.end);
  static List<SpeedWord> tokenize(String text) => [
    for (final m in RegExp(r'\S+', unicode: true).allMatches(text))
      SpeedWord(m.group(0)!, m.start, m.end),
  ];
}

class SpeedReader extends StatefulWidget {
  final List<Map<String, dynamic>> passages;
  final ReaderText Function(Map<String, dynamic>) display;
  final Object? displayRevision;
  final String? initialPassage;
  final double initialFraction, textSize;
  final int wordsPerMinute;
  final String? fontFamily;
  final Color? textColor;
  final void Function(String, double) onPosition;
  final ValueChanged<int> onSpeed;
  const SpeedReader({
    super.key,
    required this.passages,
    required this.display,
    this.displayRevision,
    this.initialPassage,
    this.initialFraction = 0,
    required this.textSize,
    this.fontFamily,
    this.textColor,
    required this.wordsPerMinute,
    required this.onPosition,
    required this.onSpeed,
  });
  @override
  State<SpeedReader> createState() => SpeedReaderState();
}

class SpeedReaderState extends State<SpeedReader> with WidgetsBindingObserver {
  Timer? _timer;
  bool _playing = false;
  int _passage = 0, _word = 0, _length = 0;
  List<SpeedWord> _words = [];
  bool get _hasWord => _words.isNotEmpty;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seek(widget.initialPassage, widget.initialFraction);
  }

  void _load(int index) {
    _passage = index;
    final text = widget.display(widget.passages[index]).text;
    _length = text.length;
    _words = SpeedWord.tokenize(text);
  }

  void _seek(String? id, double fraction) {
    if (widget.passages.isEmpty) return;
    final index = widget.passages.indexWhere((p) => p['id'] == id);
    _load(index < 0 ? 0 : index);
    _word = _words.indexWhere((w) => w.end > fraction.clamp(0, 1) * _length);
    if (_word < 0) _word = (_words.length - 1).clamp(0, _words.length);
    while (!_hasWord && _passage + 1 < widget.passages.length) {
      _load(_passage + 1);
    }
  }

  void jumpToPassage(String id, {double fraction = 0}) {
    pause();
    setState(() => _seek(id, fraction));
    _report();
  }

  void _report() {
    if (_hasWord) {
      widget.onPosition(
        widget.passages[_passage]['id'] as String,
        _words[_word].start / _length,
      );
    }
  }

  bool _move(int direction) {
    if (!_hasWord) return false;
    if (_word + direction >= 0 && _word + direction < _words.length) {
      _word += direction;
      return true;
    }
    final oldPassage = _passage, oldWord = _word;
    var index = _passage + direction;
    while (index >= 0 && index < widget.passages.length) {
      _load(index);
      if (_hasWord) {
        _word = direction > 0 ? 0 : _words.length - 1;
        return true;
      }
      index += direction;
    }
    _load(oldPassage);
    _word = oldWord;
    return false;
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    if (mounted && _playing) setState(() => _playing = false);
  }

  void _schedule() {
    _timer?.cancel();
    if (!_playing || !_hasWord) return;
    final punctuation = RegExp(r'[.!?…][”’"\x27)]*$')
        .hasMatch(_words[_word].text);
    _timer = Timer(
      Duration(
        milliseconds: (60000 / widget.wordsPerMinute * (punctuation ? 1.6 : 1))
            .round(),
      ),
      () {
        if (!mounted) return;
        final moved = _move(1);
        setState(() {
          if (!moved) _playing = false;
        });
        _report();
        _schedule();
      },
    );
  }

  @override
  void didUpdateWidget(SpeedReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.displayRevision != widget.displayRevision) {
      pause();
      final id = widget.passages.isEmpty
          ? null
          : widget.passages[_passage]['id'] as String;
      final fraction = _hasWord ? _words[_word].start / _length : 0.0;
      _seek(id, fraction);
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 80, 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(tr(context, "Speed reading")),
              const SizedBox(height: 24),
              SizedBox(
                height: 120,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _hasWord
                          ? _words[_word].text
                          : tr(context, "No extracted text available."),
                      key: const ValueKey('speed-word'),
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: widget.textSize * 1.7,
                        fontFamily: widget.fontFamily,
                        color: widget.textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              if (_hasWord)
                Text(
                  tr(context, "Word {v0} of {v1} · Section {v2}", [
                    _word + 1,
                    _words.length,
                    _passage + 1,
                  ]),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  IconButton(
                    tooltip: tr(context, "Previous word"),
                    onPressed: !_hasWord
                        ? null
                        : () {
                            pause();
                            setState(() => _move(-1));
                            _report();
                          },
                    icon: const Icon(Icons.skip_previous),
                  ),
                  IconButton(
                    tooltip: _playing
                        ? tr(context, "Pause speed reading")
                        : tr(context, "Start speed reading"),
                    onPressed: !_hasWord
                        ? null
                        : () {
                            if (_playing) {
                              pause();
                            } else {
                              setState(() => _playing = true);
                              _report();
                              _schedule();
                            }
                          },
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  ),
                  IconButton(
                    tooltip: tr(context, "Next word"),
                    onPressed: !_hasWord
                        ? null
                        : () {
                            pause();
                            setState(() => _move(1));
                            _report();
                          },
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
              Text(tr(context, "{v0} words/min", [widget.wordsPerMinute])),
              Slider(
                label: tr(context, "Words per minute"),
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
    ),
  );
}
