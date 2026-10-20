import 'package:flutter/material.dart';

import 'reader_text.dart';

typedef PageFragmentBuilder = Widget Function(
  Map<String, dynamic> passage,
  ReaderText display,
  int start,
  int end,
);

/// Screen-sized pages of extracted text. Source strings and locators are untouched.
class PagedReader extends StatefulWidget {
  final List<Map<String, dynamic>> passages;
  final ReaderText Function(Map<String, dynamic>) display;
  final TextStyle Function(Map<String, dynamic>) style;
  final PageFragmentBuilder fragmentBuilder;
  final void Function(String, double) onPosition;
  final String? initialPassage;
  final double initialFraction;
  final Object? displayRevision;
  final double textRightInset;

  const PagedReader({
    super.key,
    required this.passages,
    required this.display,
    required this.style,
    required this.fragmentBuilder,
    required this.onPosition,
    this.initialPassage,
    this.initialFraction = 0,
    this.displayRevision,
    this.textRightInset = 0,
  });

  @override
  State<PagedReader> createState() => PagedReaderState();
}

class _Fragment {
  final int passage, start, end;
  _Fragment(this.passage, this.start, this.end);
}

class PagedReaderState extends State<PagedReader> {
  PageController? _controller;
  final _pages = <List<_Fragment>>[];
  final _displays = <int, ReaderText>{};
  int _passage = 0, _offset = 0, _page = 0;
  double _width = 0, _height = 0;
  Object? _layout;
  String? _target;
  double _fraction = 0;
  late TextScaler _scaler;
  late TextDirection _direction;
  late TextStyle _defaultStyle;

  ReaderText _display(int index) => _displays.putIfAbsent(
    index,
    () => widget.display(widget.passages[index]),
  );
  bool get _done => _passage >= widget.passages.length;

  @override
  void initState() {
    super.initState();
    _target = widget.initialPassage;
    _fraction = widget.initialFraction;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Set<String> get visiblePassageIds => _pages.isEmpty
      ? <String>{}
      : {
          for (final f in _pages[_page])
            widget.passages[f.passage]['id'] as String,
        };

  ({String passageId, int start, int end, String quote})? get visibleSelection {
    if (_pages.isEmpty || _pages[_page].isEmpty) return null;
    final f = _pages[_page].first;
    final range = _display(f.passage).selection(f.start, f.end);
    if (range == null) return null;
    final quote = String.fromCharCodes(range.quote.runes.take(20000));
    return (
      passageId: widget.passages[f.passage]['id'] as String,
      start: range.start,
      end: range.start + quote.runes.length,
      quote: quote,
    );
  }

  void _rememberPosition() {
    if (_pages.isEmpty || _pages[_page].isEmpty) return;
    if (_pages[_page].first.passage >= widget.passages.length) return;
    final first = _pages[_page].first;
    _target = widget.passages[first.passage]['id'] as String;
    final length = _display(first.passage).text.length;
    _fraction = length == 0 ? 0 : first.start / length;
  }

  /// Materialize only pages needed for this position (plus one page of lookahead).
  void _addPage() {
    final fragments = <_Fragment>[];
    var remaining = _height - 16;
    while (!_done) {
      final text = _display(_passage).text;
      if (_offset >= text.length) {
        _passage++;
        _offset = 0;
        continue;
      }
      final style = _defaultStyle.merge(
        widget.style(widget.passages[_passage]),
      );
      final painter =
          TextPainter(
            text: TextSpan(text: text.substring(_offset), style: style),
            textDirection: _direction,
            textScaler: _scaler,
          )..layout(
            maxWidth: (_width - widget.textRightInset).clamp(
              1,
              double.infinity,
            ),
          );
      final lines = painter.computeLineMetrics();
      var used = 0.0, count = 0;
      for (final line in lines) {
        if (used + line.height > remaining - 2) break;
        used += line.height;
        count++;
      }
      if (count == 0 && fragments.isNotEmpty) {
        painter.dispose();
        break;
      }
      // At extreme accessibility sizes, allow one line and vertical overflow scroll.
      count = count.clamp(1, lines.length);
      var end = text.length;
      if (count < lines.length) {
        final next = lines[count];
        final pos = painter.getPositionForOffset(
          Offset(next.left + next.width / 2, next.baseline),
        );
        end = _offset + painter.getLineBoundary(pos).start;
      }
      if (end <= _offset) end = text.length;
      final slicePainter =
          TextPainter(
            text: TextSpan(
              text: text
                  .substring(_offset, end)
                  .replaceFirst(RegExp(r'[\r\n]+$'), ''),
              style: style,
            ),
            textDirection: _direction,
            textScaler: _scaler,
          )..layout(
            maxWidth: (_width - widget.textRightInset).clamp(
              1,
              double.infinity,
            ),
          );
      final height = slicePainter.height;
      slicePainter.dispose();
      painter.dispose();
      var visibleEnd = end;
      while (visibleEnd > _offset &&
          (text[visibleEnd - 1] == '\n' || text[visibleEnd - 1] == '\r')) {
        visibleEnd--;
      }
      fragments.add(_Fragment(_passage, _offset, visibleEnd));
      remaining -= height + 16;
      _offset = end;
      if (_offset < text.length) break;
    }
    if (fragments.isNotEmpty) _pages.add(fragments);
  }

  int _findTarget(String? id, double fraction) {
    final target = widget.passages.indexWhere((p) => p['id'] == id);
    if (target < 0) return 0;
    final offset = (fraction.clamp(0.0, 1.0) * _display(target).text.length)
        .round();
    var scanned = 0;
    while (true) {
      for (var i = scanned; i < _pages.length; i++) {
        for (final f in _pages[i]) {
          if (f.passage > target || (f.passage == target && f.end > offset)) {
            return i;
          }
        }
      }
      if (_done) return (_pages.length - 1).clamp(0, _pages.length);
      scanned = _pages.length;
      _addPage();
    }
  }

  void jumpToPassage(String id, {double fraction = 0}) {
    _target = id;
    _fraction = fraction;
    if (_controller == null) return;
    final index = _findTarget(id, fraction);
    if (!_done && index + 1 >= _pages.length) _addPage();
    final previous = _controller;
    setState(() {
      _page = index;
      // A new viewport starts at the requested page, avoiding stale scroll
      // extents when a distant jump has just materialized more lazy pages.
      _controller = PageController(initialPage: index);
    });
    _reportPosition();
    WidgetsBinding.instance.addPostFrameCallback((_) => previous?.dispose());
  }

  void _reportPosition() {
    _rememberPosition();
    if (_target != null) widget.onPosition(_target!, _fraction);
  }

  void _turn(int index) {
    if (index < 0 || (index >= _pages.length && _done)) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller!.jumpToPage(index);
    } else {
      _controller!.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _scaler = MediaQuery.textScalerOf(context);
      _direction = Directionality.of(context);
      _defaultStyle = DefaultTextStyle.of(context).style;
      final width = (constraints.maxWidth.clamp(0.0, 850.0) - 40)
          .clamp(1.0, double.infinity)
          .toDouble();
      final height = (constraints.maxHeight - 80).clamp(1.0, double.infinity);
      final signature = Object.hash(
        widget.displayRevision,
        widget.textRightInset,
        width,
        height,
        _scaler,
        _direction,
        _defaultStyle,
        Object.hashAll(
          widget.passages.map(
            (p) => Object.hash(p['id'], p['text'], p['type'], widget.style(p)),
          ),
        ),
      );
      if (_layout != signature) {
        _rememberPosition();
        _width = width;
        _height = height;
        _pages.clear();
        _displays.clear();
        _passage = _offset = 0;
        _layout = signature;
        _addPage();
        _page = _findTarget(_target, _fraction);
        if (!_done && _page + 1 >= _pages.length) _addPage();
        final old = _controller;
        _controller = PageController(initialPage: _page);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          old?.dispose();
          if (mounted) _reportPosition();
        });
      }
      if (_pages.isEmpty) {
        return const Center(child: Text('No extracted text available.'));
      }
      return Column(
        children: [
          Expanded(
            child: PageView.builder(
              key: ValueKey(_controller),
              controller: _controller,
              // Reading direction is explicitly left-to-right, independent of locale.
              scrollDirection: Axis.horizontal,
              reverse: _direction == TextDirection.rtl,
              itemCount: _pages.length,
              onPageChanged: (index) {
                setState(() {
                  _page = index;
                  if (!_done && index + 1 >= _pages.length) _addPage();
                });
                _reportPosition();
              },
              itemBuilder: (context, index) => _PageTurn(
                controller: _controller!,
                index: index,
                child: Center(
                  child: SizedBox(
                    width: width + 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(
                              color: Theme.of(context).dividerColor,
                            ),
                          ),
                        ),
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final f in _pages[index])
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: widget.fragmentBuilder(
                                    widget.passages[f.passage],
                                    _display(f.passage),
                                    f.start,
                                    f.end,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous page',
                  onPressed: _page == 0 ? null : () => _turn(_page - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  'Page ${_page + 1}',
                  semanticsLabel: 'Reading page ${_page + 1}',
                ),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: _page + 1 == _pages.length && _done
                      ? null
                      : () => _turn(_page + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// A small perspective and paper-edge shadow accompany the horizontal slide.
class _PageTurn extends StatelessWidget {
  final PageController controller;
  final int index;
  final Widget child;
  const _PageTurn({
    required this.controller,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final page =
            controller.hasClients && controller.position.hasContentDimensions
            ? controller.page ?? controller.initialPage.toDouble()
            : controller.initialPage.toDouble();
        final distance = (index - page).clamp(-1.0, 1.0);
        return Transform(
          alignment: Alignment.centerLeft,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(-distance * 0.12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12 * distance.abs()),
                  blurRadius: 12,
                  offset: const Offset(-4, 0),
                ),
              ],
            ),
            child: child,
          ),
        );
      },
    );
  }
}
