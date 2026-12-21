import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'local_content.dart';
import 'migration.dart';
import 'repository.dart';

class PremiumSync {
  PremiumSync(this.repo, this.owner);

  final WorkspaceRepository repo;
  final int owner;

  Future<void> run({required bool initial}) async {
    final pending = await repo.store.meta(WorkspaceMigrator.premiumSnapshot);
    final rows = await repo.store.db.query('records');
    final dirty = rows.any((row) {
      final record = jsonDecode(row['payload'] as String);
      return record['premium_remote_id'] == null ||
          record['local_dirty'] == true;
    });
    if (initial || pending != null || dirty) {
      await _push(await WorkspaceMigrator(repo).snapshot(premium: true));
    }
    await _pull();
    if (initial &&
        (await repo.store.db.query('records')).any((row) {
          final record = jsonDecode(row['payload'] as String);
          return record['premium_remote_id'] == null ||
              record['local_dirty'] == true;
        })) {
      throw StateError(
        'The workspace changed during activation. Sync again to include the new changes.',
      );
    }
  }

  Future<void> _push(Map<String, dynamic> snapshot) async {
    final rows = (snapshot['rows'] as List).cast<Map<String, dynamic>>();
    final path = 'migrations/${snapshot['id']}';
    final status = await repo.api.call(
      'migrations',
      method: 'POST',
      body: {
        'id': snapshot['id'],
        'workspace_id': snapshot['workspace_id'],
        'manifest': [
          for (final row in rows)
            {
              'entity': row['entity'],
              'local_id': row['local_id'],
              'payload_hash': row['payload_hash'],
              if (row.containsKey('file_hash')) 'file_hash': row['file_hash'],
              if (row.containsKey('file_size')) 'file_size': row['file_size'],
            },
        ],
      },
    );
    if (status['id'] != snapshot['id']) {
      throw const FormatException('Cloud returned a different snapshot.');
    }
    final receipts = {
      for (final received in status['received'] as List)
        '${received['entity']}:${received['local_id']}': received,
    };
    if (status['status'] != 'completed') {
      final records = <Map<String, dynamic>>[];
      var size = 0;
      Future<void> sendRecords() async {
        await repo.api.call(
          '$path/records',
          method: 'POST',
          body: {'records': records},
        );
        records.clear();
        size = 0;
      }

      for (final row in rows) {
        final receipt = receipts['${row['entity']}:${row['local_id']}'];
        if (receipt?['payload_hash'] != row['payload_hash']) {
          final record = {
            'entity': row['entity'],
            'local_id': row['local_id'],
            'payload_json': row['payload_json'],
          };
          final bytes = utf8.encode(jsonEncode(record)).length;
          if (records.isNotEmpty &&
              (records.length == 50 || size + bytes > 8 * 1024 * 1024)) {
            await sendRecords();
          }
          records.add(record);
          size += bytes;
        }
      }
      if (records.isNotEmpty) await sendRecords();
      for (final row in rows) {
        final receipt = receipts['${row['entity']}:${row['local_id']}'];
        if (row['file_hash'] != null &&
            receipt?['file_hash'] != row['file_hash']) {
          final bytes = await repo.store.cachedFile(row['id'] as int);
          if (bytes == null ||
              bytes.length != row['file_size'] ||
              LocalContent.hash(bytes) != row['file_hash']) {
            throw StateError(
              'The original changed during sync. The local workspace was kept.',
            );
          }
          final uploaded = await repo.api.uploadBytes(
            '$path/files/${row['local_id']}',
            bytes,
            'original',
          );
          if (uploaded['local_id'] != row['local_id'] ||
              uploaded['file_hash'] != row['file_hash']) {
            throw const FormatException('Cloud did not verify the original.');
          }
        }
      }
    }
    final result = status['status'] == 'completed'
        ? status['result']
        : await repo.api.call('$path/complete', method: 'POST');
    if (result['status'] != 'completed' ||
        result['workspace_id'] != snapshot['workspace_id']) {
      throw const FormatException(
        'Cloud did not acknowledge the complete snapshot.',
      );
    }
    final mappings = result['mappings'] as Map;
    final authoritative = result['records'] as Map;
    for (final kind in WorkspaceMigrator.entities) {
      final group = rows.where((row) => row['entity'] == kind);
      final map = mappings[kind] as Map;
      final records = authoritative[kind] as Map;
      if (map.length != group.length ||
          records.length != group.length ||
          map.values.toSet().length != group.length) {
        throw const FormatException('Cloud acknowledgement is incomplete.');
      }
      for (final row in group) {
        final id = row['local_id'];
        final record = records[id];
        if (record is! Map ||
            map[id] is! int ||
            record['id'] != map[id] ||
            record['user_id'] != owner ||
            record['version'] is! int) {
          throw const FormatException('Invalid cloud record mapping.');
        }
      }
    }
    await repo.store.db.transaction((tx) async {
      for (final row in rows) {
        final entity = row['entity'] as String;
        final id = row['id'] as int;
        final found = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: [entity, id],
        );
        if (found.isEmpty) continue;
        final current = jsonDecode(
          found.single['payload'] as String,
        ) as Map<String, dynamic>;
        final remote = authoritative[entity][row['local_id']] as Map;
        final same = found.single['payload'] == row['local_json'];
        final staged = jsonDecode(row['payload_json'] as String) as Map;
        final remoteVersion = same || staged['local_dirty'] == true
            ? remote['version']
            : current['premium_cloud_version'];
        await repo.store.writeRecord(tx, entity, {
          ...current,
          'premium_remote_id': remote['id'],
          'premium_cloud_version': remoteVersion,
          'local_dirty': !same,
        }, preserveFile: true);
      }
      await tx.delete(
        'metadata',
        where: 'key=?',
        whereArgs: [WorkspaceMigrator.premiumSnapshot],
      );
    });
  }

  Future<void> _pull() async {
    final since = await repo.store.meta('premium_cursor_v1');
    final incoming = {
      for (final kind in WorkspaceMigrator.entities)
        kind: <Map<String, dynamic>>[],
    };
    String? cutoff;
    var after = 0;
    while (true) {
      final query = Uri(
        queryParameters: {
          'after_id': '$after',
          'until': ?cutoff,
          'since': ?since,
        },
      ).query;
      final page = await repo.api.call('sync?$query');
      cutoff ??= page['cursor'] as String;
      if (page['cursor'] != cutoff) {
        throw const FormatException('Invalid sync cursor.');
      }
      for (final kind in incoming.keys) {
        for (final record
            in (page[kind] as List).cast<Map<String, dynamic>>()) {
          if (record['user_id'] != owner ||
              record['id'] is! int ||
              record['version'] is! int ||
              (record['id'] as int) <= after) {
            throw const FormatException('Invalid sync record.');
          }
          incoming[kind]!.add(record);
        }
      }
      final next = page['next_after_id'];
      if (next == null) break;
      if (next is! int || next <= after) {
        throw const FormatException('Invalid sync cursor.');
      }
      after = next;
    }
    await repo.store.db.transaction((tx) async {
      final records = await tx.query('records');
      final maps = {for (final kind in incoming.keys) kind: <int, int>{}};
      final current = {
        for (final kind in incoming.keys) kind: <int, Map<String, dynamic>>{},
      };
      var newId = repo.temporaryId();
      for (final row in records) {
        final kind = row['entity'];
        final id = row['id'] as int;
        final record =
            jsonDecode(row['payload'] as String) as Map<String, dynamic>;
        current[kind]?[id] = record;
        final remote = record['premium_remote_id'];
        if (remote is int) maps[kind]?[remote] = id;
        if (id <= newId) newId = id - 1;
      }
      for (final kind in incoming.keys.where(
        (kind) => kind != 'reading_progress',
      )) {
        for (final record in incoming[kind]!) {
          maps[kind]!.putIfAbsent(record['id'] as int, () => newId--);
        }
      }
      int? related(String kind, Object? remote) {
        if (remote == null) return null;
        final id = maps[kind]![remote];
        if (id == null) {
          throw const FormatException(
            'Cloud record is missing a source relationship.',
          );
        }
        return id;
      }

      for (final entry in incoming.entries) {
        final kind = entry.key;
        for (final record in entry.value) {
          final remote = record['id'] as int;
          final documentId = related('documents', record['document_id']);
          final id = kind == 'reading_progress'
              ? documentId!
              : maps[kind]![remote]!;
          final local = current[kind]![id];
          if (local?['local_dirty'] == true) continue;
          final metadata = Map<String, dynamic>.from(
            record['metadata_json'] as Map? ?? {},
          );
          metadata.remove('local_snapshot');
          await repo.store.writeRecord(tx, kind, {
            ...record,
            'id': id,
            'metadata_json': metadata,
            'premium_remote_id': remote,
            'premium_cloud_version': record['version'],
            'local_dirty': false,
            if (record.containsKey('document_id')) 'document_id': documentId,
            if (record.containsKey('highlight_id'))
              'highlight_id': related('highlights', record['highlight_id']),
            if (kind == 'documents')
              for (final group in ['collections', 'tags'])
                group: [
                  for (final item in record[group] as List? ?? [])
                    {...item as Map, 'id': related(group, item['id'])},
                ],
          }, preserveFile: true);
          if (kind == 'reading_progress' && record['deleted_at'] == null) {
            final position = record['position_data_json'];
            if (position is Map && position['passage_id'] is String) {
              final identity = (await tx.query(
                'identities',
                where: 'entity=? AND id=?',
                whereArgs: ['documents', id],
              )).single;
              final uuid = identity['uuid'];
              final keys = ['reader_position:$uuid', 'premium_position:$uuid'];
              final values = {
                for (final row in await tx.query(
                  'metadata',
                  where: 'key IN (?, ?)',
                  whereArgs: keys,
                ))
                  row['key']: row['value'],
              };
              if (values[keys.first] == values[keys.last]) {
                final value = jsonEncode({
                  'passage_id': position['passage_id'],
                  'fraction': position['fraction'] ?? 0,
                });
                for (final key in keys) {
                  await tx.insert('metadata', {
                    'key': key,
                    'value': value,
                  }, conflictAlgorithm: ConflictAlgorithm.replace);
                }
              }
            }
          }
        }
      }
      await tx.insert('metadata', {
        'key': 'premium_cursor_v1',
        'value': cutoff,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }
}
