import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/reader_appearance.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/reader_appearance_panel.dart';
import 'package:mobile/widgets/speed_reader.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;
import 'reading_preferences_panel_test.dart' show FailingPreferenceStore;

void main() {
  test('appearance persists across SQLite reopen and preserves source and sync state', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp(
      'reader-appearance-',
    );
    final path = '${directory.path}/reader.db';
    var store = await LocalStore.open(0, databasePath: path);
    try {
      await store.put('documents', {
        'id': -1,
        'title': 'Original',
        'passages': [
          {'id': 'p0', 'text': '😀 café\n  literal text'},
        ],
      });
      final before = await store.get('documents', -1);
      await store.setMeta(ReaderAppearance.alignmentKey, 'justify');
      await store.setMeta(ReaderAppearance.fontKey, 'sans');
      await store.setMeta(ReaderAppearance.backgroundKey, 'sepia');
      await store.setMeta(ReaderAppearance.sizeKey, '34.0');
      await store.db.close();
      store = await LocalStore.open(0, databasePath: path);
      final appearance = await ReaderAppearance.load(store);
      expect(appearance.alignment, ReaderAlignment.justify);
      expect(appearance.font, ReaderFont.sans);
      expect(appearance.background, ReaderBackground.sepia);
      expect(appearance.size, 34);
      expect(await store.get('documents', -1), before);
      expect(await store.meta('dirty'), isNull);
      expect(await store.db.query('outbox'), isEmpty);
      for (final invalid in ['NaN', 'Infinity', '-1', '999', 'nonsense']) {
        await store.setMeta(ReaderAppearance.sizeKey, invalid);
        await store.setMeta(ReaderAppearance.alignmentKey, 'unknown');
        await store.setMeta(ReaderAppearance.fontKey, 'unknown');
        await store.setMeta(ReaderAppearance.backgroundKey, 'unknown');
        final fallback = await ReaderAppearance.load(store);
        expect(fallback.size, 19);
        expect(fallback.alignment, ReaderAlignment.left);
        expect(fallback.font, ReaderFont.serif);
        expect(fallback.background, ReaderBackground.system);
      }
    } finally {
      await store.db.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'every reading palette has accessible body contrast in both app themes',
    () {
      for (final bg in ReaderBackground.values) {
        for (final dark in [false, true]) {
          final value = ReaderAppearance(background: bg);
          final a = value.surface(dark).computeLuminance();
          final b = value.text(dark).computeLuminance();
          final ratio = ((a > b ? a : b) + .05) / ((a > b ? b : a) + .05);
          expect(ratio, greaterThanOrEqualTo(4.5), reason: '${bg.name}/$dark');
        }
      }
    },
  );

  testWidgets(
    'shared settings fit narrow large-text screens and failed saves restore choice',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ReaderAppearancePanel(store: FailingPreferenceStore()),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final size = find.byType(DropdownButtonFormField<double>);
      await tester.ensureVisible(size);
      await tester.tap(size);
      await tester.pumpAndSettle();
      await tester.tap(find.text('27').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Could not save text appearance. Try again.'),
      );
      expect(
        find.text('Could not save text appearance. Try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<DropdownButtonFormField<double>>(size).initialValue,
        19,
      );
      final alignment = find.byType(DropdownButtonFormField<ReaderAlignment>);
      await tester.ensureVisible(alignment);
      await tester.tap(alignment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Right').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<ReaderAlignment>>(alignment)
            .initialValue,
        ReaderAlignment.left,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reader controls save font and background with live application and shared settings',
    (tester) async {
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Book',
        'passages': [
          {'id': 'one', 'text': '😀 café source'},
        ],
      };
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      final store = ReaderStore(doc);
      final repo = ReaderRepository(api, store);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(document: doc, repo: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      final font = find.byType(DropdownButtonFormField<ReaderFont>);
      await tester.ensureVisible(font);
      await tester.tap(font);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Noto Sans').last);
      await tester.pumpAndSettle();
      final alignment = find.byType(DropdownButtonFormField<ReaderAlignment>);
      await tester.ensureVisible(alignment);
      await tester.tap(alignment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Justified').last);
      await tester.pumpAndSettle();
      expect(store.metadata[ReaderAppearance.alignmentKey], 'justify');
      final preview = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('reader-appearance-preview')),
          matching: find.byType(Text),
        ),
      );
      expect(preview.textAlign, TextAlign.justify);
      final sepia = find.widgetWithText(ChoiceChip, 'Sepia');
      await tester.ensureVisible(sepia);
      await tester.tap(sepia);
      await tester.pumpAndSettle();
      expect(store.metadata[ReaderAppearance.fontKey], 'sans');
      expect(store.metadata[ReaderAppearance.backgroundKey], 'sepia');
      final heading = find.byTooltip('Close reader settings');
      await tester.ensureVisible(heading);
      await tester.tap(heading);
      await tester.pumpAndSettle();
      final passage = tester.widget<SelectableText>(
        find.byType(SelectableText).first,
      );
      expect(passage.textAlign, TextAlign.justify);
      expect(passage.style!.fontFamily, ReaderFont.sans.family);
      expect(passage.style!.color, ReaderBackground.sepia.foreground);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReaderAppearancePanel(store: store),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropdownButtonFormField<ReaderFont>>(font).initialValue,
        ReaderFont.sans,
      );
      expect(tester.widget<ChoiceChip>(sepia).selected, isTrue);
      expect(
        tester
            .widget<DropdownButtonFormField<ReaderAlignment>>(alignment)
            .initialValue,
        ReaderAlignment.justify,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final alignment in ReaderAlignment.values) {
    for (final mode in ['scroll', 'pages', 'speed', 'guided']) {
      testWidgets(
        'saved appearance applies on reopening $mode/${alignment.name} without backend requests',
        (tester) async {
          final doc = <String, dynamic>{
            'id': -1,
            'type': 'text',
            'title': 'Book',
            'passages': [
              {
                'id': 'one',
                'text': '😀 café source',
                'links': [
                  {'text': 'café', 'url': 'https://example.com'},
                ],
              },
            ],
          };
          var requests = 0;
          final api = WorkspaceApi(
            client: MockClient((_) async {
              requests++;
              throw StateError('No backend');
            }),
          );
          addTearDown(api.client.close);
          final store = ReaderStore(
            doc,
            preferences: {
              'reader_mode': mode,
              ReaderAppearance.alignmentKey: alignment.name,
              ReaderAppearance.fontKey: 'sans',
              ReaderAppearance.sizeKey: '27',
              ReaderAppearance.backgroundKey: 'sepia',
            },
          );
          final repo = ReaderRepository(api, store);
          for (var open = 0; open < 2; open++) {
            await tester.pumpWidget(
              MaterialApp(
                home: SourceReader(document: doc, repo: repo),
              ),
            );
            await tester.pumpAndSettle();
            final scaffold = tester.widget<Scaffold>(
              find
                  .descendant(
                    of: find.byType(SourceReader),
                    matching: find.byType(Scaffold),
                  )
                  .first,
            );
            expect(scaffold.backgroundColor, ReaderBackground.sepia.background);
            if (mode == 'speed') {
              final speed = tester.widget<SpeedReader>(
                find.byType(SpeedReader),
              );
              expect(speed.fontFamily, ReaderFont.sans.family);
              expect(speed.textSize, 27);
              expect(speed.textColor, ReaderBackground.sepia.foreground);
            } else {
              final text = tester
                  .widgetList<SelectableText>(find.byType(SelectableText))
                  .first;
              expect(text.textAlign, alignment.textAlign);
              expect(text.style!.fontFamily, ReaderFont.sans.family);
              expect(text.style!.fontSize, 27);
              expect(text.style!.color, ReaderBackground.sepia.foreground);
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
            await tester.pumpAndSettle();
          }
          expect(requests, 0);
          expect(doc['passages'][0]['text'], '😀 café source');
        },
      );
    }
  }
}
