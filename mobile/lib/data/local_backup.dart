import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import 'store.dart';

/// A portable snapshot. No paths from the archive are extracted to disk.
class LocalBackup {
  static const maxBytes = 256 * 1024 * 1024;
  static const tables = {
    'records': {'entity', 'id', 'payload'},
    'identities': {'entity', 'id', 'uuid'},
    'metadata': {'key', 'value'},
    'outbox': {
      'id',
      'type',
      'entity',
      'local_id',
      'payload',
      'error',
      'current',
      'created_at',
    },
  };
  final Map<String, List<Map<String, dynamic>>> rows;
  final Map<int, Uint8List> files;
  final Map<String, String> preferences;
  final List<String> pendingShares;
  LocalBackup._(this.rows, this.files, this.preferences, this.pendingShares);

  static Future<Uint8List> export(
    LocalStore store, {
    Map<String, String> preferences = const {},
    List<String> pendingShares = const [],
  }) async {
    await store.workspaceId();
    return store.db.transaction((tx) async {
      final data = <String, dynamic>{};
      for (final table in tables.keys) {
        data[table] = await tx.query(table);
      }
      final archive = Archive();
      final hashes = <String, String>{};
      for (final row in await tx.query('files', columns: ['document_id'])) {
        final id = row['document_id'] as int;
        final bytes = (await LocalStore.readFile(tx, id))!;
        final name = 'files/$id.bin';
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
        hashes[name] = sha256.convert(bytes).toString();
      }
      final payload = <String, dynamic>{
        'format': 'reading-workspace-local-v2',
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'tables': data,
        'files': hashes,
        'preferences': preferences,
        'pending_shares': pendingShares,
      };
      // Retain readable entity projections for tools that inspect older exports.
      for (final entity in [
        'documents',
        'notes',
        'highlights',
        'reading_progress',
        'collections',
        'tags',
      ]) {
        payload[entity] = [
          for (final row in data['records'] as List)
            if (row['entity'] == entity) jsonDecode(row['payload'] as String),
        ];
      }
      final json = utf8.encode(jsonEncode(payload));
      archive.addFile(ArchiveFile('workspace.json', json.length, json));
      final expanded = archive.fold<int>(0, (sum, file) => sum + file.size);
      if (expanded > maxBytes) {
        throw const FormatException('Backup exceeds the 256 MiB limit.');
      }
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      if (bytes.length > maxBytes) {
        throw const FormatException('Backup exceeds the 256 MiB limit.');
      }
      return bytes;
    });
  }

  static LocalBackup decode(Uint8List bytes) {
    try {
      if (bytes.isEmpty || bytes.length > maxBytes) {
        throw const FormatException('Backup must be at most 256 MiB.');
      }
      // Preflight central-directory sizes before any decompression. The decoder
      // coalesces duplicate names, so reject duplicates here as well.
      final directory = ZipDirectory()..read(InputMemoryStream(bytes));
      var declaredSize = 0;
      final declaredNames = <String>{};
      if (directory.fileHeaders.length > 100000) {
        throw const FormatException('Too many backup entries.');
      }
      for (final header in directory.fileHeaders) {
        declaredSize += header.uncompressedSize;
        if (header.uncompressedSize < 0 ||
            declaredSize > maxBytes ||
            !declaredNames.add(header.filename) ||
            (header.externalFileAttributes >> 16) & 0xf000 == 0xa000) {
          throw const FormatException('Invalid backup entries or size.');
        }
      }
      final archive = ZipDecoder().decodeBytes(bytes);
      final names = <String>{};
      var expanded = 0;
      for (final file in archive) {
        expanded += file.size;
        if (!file.isFile ||
            !names.add(file.name) ||
            file.size < 0 ||
            expanded > maxBytes ||
            (file.name != 'workspace.json' &&
                !RegExp(r'^files/-?\d+\.bin$').hasMatch(file.name))) {
          throw const FormatException('Invalid backup entries or size.');
        }
      }
      final manifest = archive.find('workspace.json');
      if (manifest == null) {
        throw const FormatException('Missing workspace.json.');
      }
      for (final header in directory.fileHeaders) {
        final content = archive.find(header.filename)!.content;
        if (content.length != header.uncompressedSize ||
            getCrc32(content) != header.crc32) {
          throw const FormatException('Damaged backup entry.');
        }
      }
      final payload = jsonDecode(utf8.decode(manifest.content)) as Map;
      final rows = <String, List<Map<String, dynamic>>>{};
      final preferences = <String, String>{};
      if (payload['format'] == 'reading-workspace-local-v2') {
        final raw = payload['tables'] as Map;
        for (final table in tables.keys) {
          rows[table] = [
            for (final row in raw[table] as List)
              Map<String, dynamic>.from(row as Map),
          ];
          for (final row in rows[table]!) {
            if (row.keys.toSet().difference(tables[table]!).isNotEmpty ||
                !row.keys.toSet().containsAll(tables[table]!)) {
              throw const FormatException('Invalid backup table columns.');
            }
          }
        }
        for (final entry in (payload['preferences'] as Map).entries) {
          if (!['app_theme', 'audio_language'].contains(entry.key) ||
              entry.value is! String) {
            throw const FormatException('Invalid backup preferences.');
          }
          preferences[entry.key as String] = entry.value as String;
        }
        if (preferences['app_theme'] != null &&
            !['light', 'dark'].contains(preferences['app_theme'])) {
          throw const FormatException('Invalid theme.');
        }
        final language = preferences['audio_language'];
        if (language != null &&
            language != 'auto' &&
            !RegExp(r'^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$').hasMatch(language)) {
          throw const FormatException('Invalid audio language.');
        }
      } else if (payload['format'] == 'reading-workspace-local-v1') {
        rows.addAll({for (final key in tables.keys) key: []});
        for (final entity in [
          'documents',
          'notes',
          'highlights',
          'reading_progress',
          'collections',
          'tags',
        ]) {
          for (final record in payload[entity] as List) {
            rows['records']!.add({
              'entity': entity,
              'id': record['id'],
              'payload': jsonEncode(record),
            });
          }
        }
        rows['metadata']!.add({
          'key': 'workspace_id',
          'value': payload['workspace_id'] as String,
        });
      } else {
        throw const FormatException('Unsupported backup version.');
      }
      final keys = <String>{};
      for (final row in rows['records']!) {
        if (row['entity'] is! String ||
            row['id'] is! int ||
            !keys.add('${row['entity']}:${row['id']}')) {
          throw const FormatException('Invalid or duplicate record.');
        }
        final record = jsonDecode(row['payload'] as String) as Map;
        if (record['id'] != row['id']) {
          throw const FormatException('Record identity mismatch.');
        }
      }
      final files = <int, Uint8List>{};
      for (final file in archive.where(
        (file) => file.name.startsWith('files/'),
      )) {
        final id = int.parse(file.name.substring(6, file.name.length - 4));
        final content = Uint8List.fromList(file.content);
        if (content.length != file.size ||
            !keys.contains('documents:$id') ||
            files.containsKey(id)) {
          throw const FormatException('Invalid original file.');
        }
        files[id] = content;
        if (payload['format'] == 'reading-workspace-local-v2' &&
            (payload['files'] as Map)[file.name] !=
                sha256.convert(content).toString()) {
          throw const FormatException('Original file checksum mismatch.');
        }
      }
      if (payload['format'] == 'reading-workspace-local-v2' &&
          (payload['files'] as Map).length != files.length) {
        throw const FormatException('Missing original files.');
      }
      for (final row in rows['records']!) {
        final record = jsonDecode(row['payload'] as String) as Map;
        if (row['entity'] == 'documents' &&
            record['has_file'] == true &&
            record['deleted_at'] == null &&
            !files.containsKey(row['id'])) {
          throw const FormatException('Missing original file.');
        }
      }
      final pendingShares = List<String>.from(
        payload['pending_shares'] as List? ?? [],
      );
      return LocalBackup._(rows, files, preferences, pendingShares);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid or damaged workspace backup.');
    }
  }

  /// Only empty destinations are accepted; the previous workspace is never changed.
  Future<void> restore(LocalStore destination) async {
    await destination.db.transaction((tx) async {
      for (final table in [...tables.keys, 'files']) {
        if ((await tx.rawQuery('SELECT 1 FROM $table LIMIT 1')).isNotEmpty) {
          throw StateError('Restore requires a new, empty workspace.');
        }
      }
      for (final table in tables.keys) {
        for (final row in rows[table]!) {
          await tx.insert(table, row);
        }
      }
      // Rebuild search using the same visibility rules, preserving UUIDs.
      for (final row in rows['records']!) {
        await destination.writeRecord(
          tx,
          row['entity'] as String,
          Map<String, dynamic>.from(jsonDecode(row['payload'] as String)),
        );
      }
      for (final row in rows['records']!) {
        await tx.insert(
          'records',
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final entry in files.entries) {
        await tx.insert('files', {
          'document_id': entry.key,
          'bytes': entry.value,
        });
      }
      await tx.delete('metadata', where: 'key=?', whereArgs: ['mode']);
      await tx.insert('metadata', {'key': 'mode', 'value': 'local'});
    });
  }
}
