import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/local_backup.dart';
import 'package:mobile/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List rewrite(
  Uint8List bytes,
  void Function(Map<String, dynamic>) edit, {
  String? extraName,
  bool omitFile = false,
}) {
  final original = ZipDecoder().decodeBytes(bytes);
  final payload = Map<String, dynamic>.from(
    jsonDecode(utf8.decode(original.find('workspace.json')!.content)),
  );
  edit(payload);
  final archive = Archive();
  for (final file in original) {
    if (file.name != 'workspace.json' && !omitFile) archive.addFile(file);
  }
  final json = utf8.encode(jsonEncode(payload));
  archive.addFile(ArchiveFile('workspace.json', json.length, json));
  if (extraName != null) archive.addFile(ArchiveFile(extraName, 1, [0]));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  late LocalStore source, target;
  late Directory directory;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('local-backup-test-');
    source = await LocalStore.open(
      0,
      databasePath: '${directory.path}/source.db',
    );
    target = await LocalStore.open(
      0,
      databasePath: '${directory.path}/target.db',
    );
    await source.put('documents', {
      'id': -1,
      'title': 'Café 📚',
      'has_file': true,
      'version': 3,
      'extracted_text': 'A😀B',
    });
    await source.file(-1, Uint8List.fromList([1, 2, 3, 255]));
    await source.put('notes', {
      'id': -2,
      'document_id': -1,
      'body': 'Preserved note',
      'metadata_json': {'note_key': 'stable-note-key'},
    });
    await source.put('highlights', {
      'id': -3,
      'document_id': -1,
      'selected_text': '😀',
      'locator_json': {'passage_id': 'p0', 'start': 1, 'end': 2},
    });
    await source.put('notes', {
      'id': -4,
      'document_id': -1,
      'body': 'Deleted note',
      'deleted_at': '2026-10-28T00:00:00Z',
    });
    await source.put('collections', {'id': -5, 'name': 'Ideas'});
    await source.put('tags', {'id': -6, 'name': 'Essay'});
    await source.put('reading_progress', {
      'id': -1,
      'document_id': -1,
      'progress_value': 0.5,
    });
    await source.setActiveReader(-1);
    await source.saveReaderPosition(-1, {'passage_id': 'p0', 'fraction': 0.4});
    await source.setMeta('migration_recovery', '{"snapshot":"keep"}');
    await source.setMeta('reader_hide_repeated_headers', 'true');
    await source.db.insert('outbox', {
      'id': 'operation-1',
      'type': 'create_note',
      'entity': 'notes',
      'local_id': -2,
      'payload': '{}',
      'created_at': 1,
    });
  });
  tearDown(() async {
    await source.db.close();
    await target.db.close();
    await directory.delete(recursive: true);
  });

  test('complete round trip preserves raw data, files, UUIDs, locators and preferences', () async {
    final original = Uint8List(3 * 1024 * 1024 + 17);
    original[original.length - 1] = 255;
    await source.file(-1, original);
    final bytes = await source.exportArchive(
      preferences: {'app_theme': 'dark', 'audio_language': 'it-IT'},
      pendingShares: ['https://example.org/article'],
    );
    final backup = LocalBackup.decode(bytes);
    await backup.restore(target);
    for (final table in LocalBackup.tables.keys.where((t) => t != 'metadata')) {
      expect(await target.db.query(table), await source.db.query(table));
    }
    for (final row in await source.db.query('metadata')) {
      expect(await target.meta(row['key'] as String), row['value']);
    }
    expect(await target.cachedFile(-1), original);
    expect(await target.readerPosition(-1), await source.readerPosition(-1));
    expect(await target.activeReader(), await source.activeReader());
    expect((await target.search('Preserved')).single['id'], -2);
    expect(await target.search('Deleted'), isEmpty);
    expect(backup.preferences, {
      'app_theme': 'dark',
      'audio_language': 'it-IT',
    });
    expect(backup.pendingShares, ['https://example.org/article']);
    expect(await target.meta('mode'), 'local');
  });

  test(
    'restore refuses occupied workspace without changing its data',
    () async {
      final before = await source.db.query('records');
      final backup = LocalBackup.decode(await source.exportArchive());
      await expectLater(backup.restore(source), throwsStateError);
      expect(await source.db.query('records'), before);
      expect(await source.cachedFile(-1), [1, 2, 3, 255]);
    },
  );

  test('failed transaction rolls back every table and original file', () async {
    final bytes = rewrite(await source.exportArchive(), (payload) {
      final identities = payload['tables']['identities'] as List;
      identities[1]['uuid'] = identities[0]['uuid'];
    });
    await expectLater(
      LocalBackup.decode(bytes).restore(target),
      throwsA(isA<DatabaseException>()),
    );
    for (final table in [...LocalBackup.tables.keys, 'files', 'search_index']) {
      expect(await target.db.query(table), isEmpty);
    }
  });

  test('legacy v1 archive imports its records and originals', () async {
    final bytes = rewrite(await source.exportArchive(), (payload) {
      payload['format'] = 'reading-workspace-local-v1';
      payload['workspace_id'] = 'legacy-workspace';
      payload.remove('tables');
      payload.remove('files');
      payload.remove('preferences');
    });
    await LocalBackup.decode(bytes).restore(target);
    expect((await target.get('notes', -2))!['body'], 'Preserved note');
    expect(await target.cachedFile(-1), [1, 2, 3, 255]);
    expect(await target.meta('workspace_id'), 'legacy-workspace');
    expect(await target.identity('notes', -2), isNotEmpty);
  });

  test('rejects malformed, unsupported and unsafe archives', () async {
    final bytes = await source.exportArchive();
    for (final broken in [
      Uint8List.fromList([1, 2, 3]),
      rewrite(bytes, (p) => p['format'] = 'unknown'),
      rewrite(bytes, (_) {}, extraName: '../outside'),
      rewrite(bytes, (p) => p['tables']['records'][0]['id'] = 999),
      rewrite(bytes, (p) => p['preferences'] = {'app_theme': 'invalid'}),
      rewrite(bytes, (p) => p['files']['files/-1.bin'] = 'wrong'),
      rewrite(bytes, (_) {}, omitFile: true),
    ]) {
      expect(() => LocalBackup.decode(broken), throwsFormatException);
    }
    expect(await target.db.query('records'), isEmpty);
  });

  test('retained mode cannot activate transport during restore', () async {
    await source.setMeta('mode', 'synced');
    await source.setMeta('entitlement', '{"active":true}');
    await LocalBackup.decode(await source.exportArchive()).restore(target);
    expect(await target.meta('mode'), 'local');
    expect(await target.meta('entitlement'), '{"active":true}');
  });
}
