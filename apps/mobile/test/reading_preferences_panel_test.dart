import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/widgets/reading_preferences_panel.dart';

class FailingPreferenceStore implements LocalStore {
  @override
  Future<String?> meta(String key) async => null;
  @override
  Future<void> setMeta(String key, String? value) async =>
      throw StateError('Disk unavailable');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'failed preference write reports error and keeps both switches unchanged',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReadingPreferencesPanel(store: FailingPreferenceStore()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(SwitchListTile, 'Hide repeated headers'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not save reading settings'),
        findsOneWidget,
      );
      expect(
        tester
            .widgetList<SwitchListTile>(find.byType(SwitchListTile))
            .every((w) => !w.value),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
