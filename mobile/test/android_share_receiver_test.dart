import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/android_share_receiver.dart';
import 'package:mobile/data/share_inbox.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Map<String, String>> native;
  late List<String> acknowledgements;
  late List<Object> errors;
  late ShareInbox durable;
  late AndroidShareReceiver receiver;
  String? stored;
  var failWrite = false;
  var failAck = false;
  Completer<void>? receiveGate;

  setUp(() {
    native = [];
    acknowledgements = [];
    errors = [];
    stored = null;
    failWrite = false;
    failAck = false;
    receiveGate = null;
    durable = ShareInbox(
      read: () async => stored,
      write: (value) async {
        if (failWrite) throw StateError('Storage unavailable');
        stored = value;
      },
    );
    receiver = AndroidShareReceiver(
      receive: (text) async {
        await receiveGate?.future;
        final url = ShareInbox.urlFromText(text);
        if (url != null) await durable.add(url);
        return true;
      },
      onError: errors.add,
    );
    messenger.setMockMethodCallHandler(AndroidShareReceiver.channel, (
      call,
    ) async {
      if (call.method == 'pending') return [...native];
      if (call.method == 'acknowledge') {
        if (failAck) throw PlatformException(code: 'disk');
        final id = call.arguments['id'] as String;
        acknowledgements.add(id);
        native.removeWhere((entry) => entry['id'] == id);
        return null;
      }
      throw MissingPluginException();
    });
  });
  tearDown(() {
    receiver.dispose();
    messenger.setMockMethodCallHandler(AndroidShareReceiver.channel, null);
  });

  test(
    'startup recovers a receipt delivered before Flutter subscribed',
    () async {
      native.add({'id': 'cold', 'text': 'https://example.com/cold'});
      await receiver.start();
      expect(durable.pending, ['https://example.com/cold']);
      expect(acknowledgements, ['cold']);
      expect(errors, isEmpty);
    },
  );

  test('resume rereads storage even without a delivery notification', () async {
    await receiver.start();
    native.add({'id': 'warm', 'text': 'https://example.com/warm'});
    await receiver.drain();
    expect(durable.pending, ['https://example.com/warm']);
    expect(native, isEmpty);
  });

  test('failed durable write keeps native receipt for retry', () async {
    native.add({'id': 'retry', 'text': 'https://example.com/retry'});
    failWrite = true;
    await receiver.start();
    expect(errors, hasLength(1));
    expect(acknowledgements, isEmpty);
    expect(native, hasLength(1));
    failWrite = false;
    await receiver.drain();
    expect(durable.pending, ['https://example.com/retry']);
    expect(native, isEmpty);
  });

  test(
    'failed acknowledgement replays without duplicating durable URL',
    () async {
      native.add({'id': 'retry', 'text': 'https://example.com/retry'});
      failAck = true;
      await receiver.start();
      expect(native, hasLength(1));
      failAck = false;
      await receiver.drain();
      expect(durable.pending, ['https://example.com/retry']);
      expect(native, isEmpty);
      expect(errors, hasLength(1));
    },
  );

  test(
    'a second arrival while draining is read and acknowledged independently',
    () async {
      native.add({'id': 'first', 'text': 'https://example.com/first'});
      receiveGate = Completer<void>();
      final first = receiver.start();
      await Future<void>.delayed(Duration.zero);
      native.add({'id': 'second', 'text': 'https://example.com/second'});
      final second = receiver.drain();
      expect(acknowledgements, isEmpty);
      receiveGate!.complete();
      await Future.wait([first, second]);
      expect(durable.pending, [
        'https://example.com/first',
        'https://example.com/second',
      ]);
      expect(acknowledgements, ['first', 'second']);
      expect(native, isEmpty);
    },
  );

  test('a rejected receipt stays queued and does not block disposal', () async {
    receiver.dispose();
    receiver = AndroidShareReceiver(
      receive: (_) async => false,
      onError: errors.add,
    );
    native.add({'id': 'retained', 'text': 'https://example.com/retained'});
    await receiver.start();
    expect(native, hasLength(1));
    expect(acknowledgements, isEmpty);
  });
}
