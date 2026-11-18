import 'package:flutter/services.dart';

/// Native receipts are acknowledged only after the durable Dart inbox accepts
/// them. Notifications are hints; startup/resume always reread native storage.
class AndroidShareReceiver {
  static const channel = MethodChannel('com.quolivra.app/share_inbox');
  final Future<bool> Function(String text) receive;
  final void Function(Object error) onError;
  final Future<bool> Function(Map<String, dynamic> receipt)? receiveFile;
  Future<void>? _draining;
  bool _again = false;
  bool _closed = false;

  AndroidShareReceiver({
    required this.receive,
    required this.onError,
    this.receiveFile,
  });

  Future<void> start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await drain();
    });
    return drain();
  }

  Future<void> drain() {
    if (_closed) return Future.value();
    if (_draining != null) {
      _again = true;
      return _draining!;
    }
    return _draining = _read()
        .catchError((Object error) {
          if (!_closed) onError(error);
        })
        .whenComplete(() => _draining = null);
  }

  Future<void> _read() async {
    do {
      _again = false;
      final entries = await channel.invokeListMethod<dynamic>('pending') ?? [];
      for (final raw in entries) {
        if (_closed) return;
        final entry = Map<String, dynamic>.from(raw as Map);
        final accepted = entry.containsKey('path')
            ? await (receiveFile?.call(entry) ?? Future.value(false))
            : await receive(entry['text'] as String);
        if (!accepted || _closed) return;
        await channel.invokeMethod<void>('acknowledge', {'id': entry['id']});
      }
    } while (_again && !_closed);
  }

  void dispose() {
    _closed = true;
    channel.setMethodCallHandler(null);
  }
}
