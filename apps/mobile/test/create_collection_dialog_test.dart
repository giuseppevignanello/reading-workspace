import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/create_collection_dialog.dart';

Future<void> openDialog(
  WidgetTester tester,
  Future<void> Function(String) onCreate,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            child: const Text('Open'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => CreateCollectionDialog(onCreate: onCreate),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'blank names stay disabled, write failures retain input and retry cannot submit twice',
    (tester) async {
      var calls = 0;
      var pending = Completer<void>();
      final names = <String>[];
      await openDialog(tester, (name) {
        calls++;
        names.add(name);
        return pending.future;
      });
      FilledButton button() =>
          tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button().onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(button().onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  Research  ');
      await tester.pump();
      final create = button().onPressed!;
      create();
      create();
      await tester.pump();
      expect(calls, 1);
      expect(button().onPressed, isNull);
      pending.completeError(StateError('Local save failed'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Local save failed'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '  Research  ',
      );
      pending = Completer<void>();
      await tester.tap(find.text('Create'));
      await tester.pump();
      pending.complete();
      await tester.pumpAndSettle();
      expect(names, ['Research', 'Research']);
      expect(find.byType(CreateCollectionDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard submit and dismissal while saving keep route/controller lifecycle valid',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await openDialog(tester, (_) {
        calls++;
        return pending.future;
      });
      await tester.enterText(find.byType(TextField), 'Research');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(calls, 1);
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      expect(find.byType(CreateCollectionDialog), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
