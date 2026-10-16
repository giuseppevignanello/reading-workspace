import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/reading_checkpoint.dart';
import 'package:mobile/data/store.dart';

class CheckpointStore implements LocalStore {
  final writes = <Map<String, dynamic>>[];
  Completer<void>? gate;
  int failures = 0;

  @override
  Future<void> saveReaderPosition(
    int documentId,
    Map<String, dynamic> position,
  ) async {
    final wait = gate;
    gate = null;
    if (wait != null) await wait.future;
    if (failures > 0) {
      failures--;
      throw StateError('Disk unavailable');
    }
    writes.add(Map.from(position));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'throttles continuous scrolling and flushes the newest pending position',
    (tester) async {
      final store = CheckpointStore();
      final checkpoint = ReadingCheckpoint(
        store,
        -1,
        onError: (e) => fail('$e'),
      );
      for (var i = 0; i < 8; i++) {
        checkpoint.update('p$i', 0.2);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(store.writes.length, 1);
      expect(store.writes.first['passage_id'], 'p5');
      await checkpoint.flush();
      expect(store.writes.last['passage_id'], 'p7');
      checkpoint.dispose();
    },
  );

  testWidgets(
    'serializes slow writes and retries failure without regressing newer checkpoints',
    (tester) async {
      final store = CheckpointStore();
      final errors = <Object>[];
      final checkpoint = ReadingCheckpoint(store, -1, onError: errors.add);
      final gate = Completer<void>();
      store.gate = gate;
      store.failures = 1;
      checkpoint.update('old', 0);
      final oldWrite = checkpoint.flush();
      await tester.pump();
      checkpoint.update('new', 0.5);
      final newWrite = checkpoint.flush();
      gate.complete();
      await oldWrite;
      await newWrite;
      await checkpoint.flush();
      expect(errors.length, 1);
      expect(store.writes, [
        {'passage_id': 'new', 'fraction': 0.5},
      ]);
      store.failures = 1;
      checkpoint.update('retry', 0.7);
      await checkpoint.flush();
      await checkpoint.flush();
      expect(store.writes.last['passage_id'], 'retry');
      checkpoint.dispose();
    },
  );
}
