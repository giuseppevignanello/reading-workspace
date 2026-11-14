import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:mobile/data/share_inbox.dart';

void main() {
  test('theme survives restart, serializes rapid choices and recovers failed writes', () async {
    String? saved;
    final gate = Completer<void>();
    var first = true;
    final preference = AppAppearance(
      read: () async => saved,
      write: (value) async {
        if (first) {
          first = false;
          await gate.future;
          throw StateError('Disk unavailable');
        }
        saved = value;
      },
    );
    final failed = expectLater(preference.toggle(), throwsStateError);
    final latest = preference.toggle();
    gate.complete();
    await failed;
    await latest;
    expect(saved, 'light');
    await preference.toggle();
    final restarted = AppAppearance(
      read: () async => saved,
      write: (_) async {},
    );
    await restarted.load();
    expect(restarted.value, ThemeMode.dark);
    saved = 'invalid';
    await restarted.load();
    expect(restarted.value, ThemeMode.light);
    preference.dispose();
    restarted.dispose();
  });
  test('simultaneous shares persist independently and only acknowledged URL is removed', () async {
    String? saved;
    var fail = false;
    ShareInbox inbox() => ShareInbox(
      read: () async => saved,
      write: (value) async {
        if (fail) throw StateError('Storage unavailable');
        saved = value;
      },
    );
    final first = inbox();
    await Future.wait([
      first.add('https://a.test/1'),
      first.add('https://b.test/2'),
      first.add('https://a.test/1'),
    ]);
    final restarted = inbox();
    await restarted.load();
    expect(restarted.pending.length, 2);
    fail = true;
    await expectLater(
      restarted.acknowledge('https://a.test/1'),
      throwsStateError,
    );
    expect(restarted.pending.length, 2);
    fail = false;
    await restarted.acknowledge('https://a.test/1');
    expect(restarted.pending, ['https://b.test/2']);
    final again = inbox();
    await again.load();
    expect(again.pending, ['https://b.test/2']);
  });
  test('share captions preserve URL queries and balanced parentheses', () {
    expect(
      ShareInbox.urlFromText('Article (https://example.com/a?x=1&y=2).'),
      'https://example.com/a?x=1&y=2',
    );
    expect(
      ShareInbox.urlFromText('https://example.com/Article_(topic)'),
      'https://example.com/Article_(topic)',
    );
    expect(ShareInbox.urlFromText('https://user:secret@example.com'), isNull);
    expect(ShareInbox.urlFromText('No link here'), isNull);
    expect(
      ShareInbox.urlFromText('https://example.com/?signed=value!'),
      'https://example.com/?signed=value!',
    );
  });
  test('share captions skip invalid links before a valid article URL', () {
    expect(
      ShareInbox.urlFromText(
        'https:// https://user:secret@example.com https://example.com/article',
      ),
      'https://example.com/article',
    );
  });
}
