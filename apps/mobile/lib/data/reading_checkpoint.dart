import 'dart:async';

import 'store.dart';

/// Coalesces scroll updates and serializes local writes without touching sync.
class ReadingCheckpoint {
  final LocalStore store;
  final int documentId;
  final void Function(Object) onError;
  Timer? _timer;
  int _generation = 0;
  Map<String, dynamic>? _pending;
  Future<void> _writes = Future.value();

  ReadingCheckpoint(this.store, this.documentId, {required this.onError});

  void update(String passageId, double fraction) {
    _generation++;
    _pending = {'passage_id': passageId, 'fraction': fraction.clamp(0.0, 1.0)};
    // A throttle, rather than debounce, also saves during continuous scrolling.
    _timer ??= Timer(const Duration(milliseconds: 600), () {
      _timer = null;
      unawaited(flush());
    });
  }

  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    final position = _pending;
    final generation = _generation;
    _pending = null;
    if (position != null) {
      _writes = _writes.then((_) async {
        try {
          await store.saveReaderPosition(documentId, position);
        } catch (error) {
          // Retain a failed position unless a newer position is already queued.
          if (generation == _generation) _pending ??= position;
          onError(error);
        }
      });
    }
    return _writes;
  }

  void dispose() {
    unawaited(flush());
  }
}
