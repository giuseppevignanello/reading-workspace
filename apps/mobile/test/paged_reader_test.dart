import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/paged_reader.dart';
import 'package:mobile/widgets/reader_text.dart';

void main() {
  testWidgets(
    'packs paragraphs and covers Unicode text exactly across pages and repagination',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final key = GlobalKey<PagedReaderState>();
      final source = List.generate(120, (i) => 'word$i 😀 cafe\u0301 ').join();
      final passages = [
        {'id': 'a', 'text': 'A heading', 'type': 'h2'},
        {'id': 'b', 'text': 'Short paragraph.', 'type': 'p'},
        {'id': 'c', 'text': source, 'type': 'p'},
        {'id': 'd', 'text': 'The end.', 'type': 'p'},
      ];
      final ranges = <String, Map<int, int>>{};
      final positions = <String>[];
      var builds = 0;
      Widget reader({double size = 19, double scale = 1}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 700),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(
            body: PagedReader(
              key: key,
              passages: passages,
              display: (p) => ReaderText(p['text']!),
              style: (p) => TextStyle(
                fontSize: p['type'] == 'h2' ? size * 1.4 : size,
                height: 1.75,
              ),
              fragmentBuilder: (p, display, start, end) {
                builds++;
                ranges.putIfAbsent(p['id']!, () => {})[start] = end;
                return SelectableText(
                  display.text.substring(start, end),
                  style: TextStyle(
                    fontSize: p['type'] == 'h2' ? size * 1.4 : size,
                    height: 1.75,
                  ),
                );
              },
              onPosition: (id, fraction) => positions.add(id),
            ),
          ),
        ),
      );
      await tester.pumpWidget(reader());
      await tester.pumpAndSettle();
      expect(builds, lessThan(12));
      var turns = 0;
      while (tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Next page',
                ),
              )
              .onPressed !=
          null) {
        await tester.tap(find.byTooltip('Next page'));
        await tester.pumpAndSettle();
        for (final state in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        )) {
          if (state.position.axis == Axis.vertical) {
            expect(state.position.maxScrollExtent, 0);
          }
        }
        expect(++turns, lessThan(150));
      }
      expect(turns, greaterThan(2));
      for (final p in passages) {
        final slices = ranges[p['id']]!;
        final starts = slices.keys.toList()..sort();
        var offset = 0;
        for (final start in starts) {
          expect(start, offset);
          offset = slices[start]!;
          final slice = p['text']!.substring(start, offset);
          expect(slice.runes, isNot(contains(0xfffd)));
        }
        expect(offset, p['text']!.length);
      }
      expect(positions.last, anyOf('c', 'd'));
      key.currentState!.jumpToPassage('c', fraction: 0.55);
      await tester.pumpAndSettle();
      final before = key.currentState!.visibleSelection!;
      expect(before.passageId, 'c');
      expect(before.start, greaterThan(0));
      await tester.pumpWidget(reader(size: 27, scale: 1.3));
      await tester.pumpAndSettle();
      final after = key.currentState!.visibleSelection!;
      expect(after.passageId, 'c');
      expect(after.start, lessThanOrEqualTo(before.start));
      expect(after.end, greaterThan(before.start));
      await tester.binding.setSurfaceSize(const Size(700, 390));
      await tester.pumpAndSettle();
      expect(key.currentState!.visibleSelection!.passageId, 'c');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
