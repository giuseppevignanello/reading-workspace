import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'local_backup.dart';

import 'package:uuid/uuid.dart';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

class LocalStore {
  final Database db;
  LocalStore(this.db);

  static Future<String> resolveInstalledPath(String savedPath) async {
    if (await File(savedPath).exists()) return savedPath;
    final candidate = path.join(
      await getDatabasesPath(),
      path.basename(savedPath),
    );
    return await File(candidate).exists() ? candidate : savedPath;
  }

  static Future<LocalStore> open(int userId, {String? databasePath}) async {
    final database = await openDatabase(
      databasePath ??
          path.join(
            await getDatabasesPath(),
            userId == 0 ? 'reading_local.db' : 'reading_$userId.db',
          ),
      version: 2,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'CREATE TABLE identities (entity TEXT,id INTEGER,uuid TEXT NOT NULL UNIQUE, PRIMARY KEY(entity,id))',
          );
        }
      },
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE identities (entity TEXT,id INTEGER,uuid TEXT NOT NULL UNIQUE, PRIMARY KEY(entity,id))',
        );
        await db.execute(
          'CREATE TABLE records (entity TEXT, id INTEGER, payload TEXT NOT NULL, PRIMARY KEY(entity,id))',
        );
        try {
          await db.execute(
            "CREATE VIRTUAL TABLE search_index USING fts5(record_key UNINDEXED, text, tokenize='unicode61')",
          );
        } on DatabaseException {
          await db.execute(
            'CREATE VIRTUAL TABLE search_index USING fts4(record_key, text, tokenize=unicode61)',
          );
        }
        await db.execute(
          'CREATE TABLE outbox (id TEXT PRIMARY KEY, type TEXT, entity TEXT, local_id INTEGER, payload TEXT, error TEXT, current TEXT, created_at INTEGER)',
        );
        await db.execute(
          'CREATE TABLE metadata (key TEXT PRIMARY KEY,value TEXT)',
        );
        await db.execute(
          'CREATE TABLE files (document_id INTEGER PRIMARY KEY, bytes BLOB)',
        );
      },
    );
    return LocalStore(database);
  }

  Future<void> put(String entity, Map<String, dynamic> value, {int? key}) =>
      db.transaction((tx) => writeRecord(tx, entity, value, key: key));
  Future<void> writeRecord(
    DatabaseExecutor tx,
    String entity,
    Map<String, dynamic> value, {
    int? key,
    bool preserveFile = false,
  }) async {
    final id = key ?? value['id'] as int;
    await tx.insert('identities', {
      'entity': entity,
      'id': id,
      'uuid': const Uuid().v4(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await tx.delete(
      'search_index',
      where: 'record_key=?',
      whereArgs: ['$entity:$id'],
    );
    if (!preserveFile &&
        value['deleted_at'] != null &&
        entity != 'notes' &&
        entity != 'documents' &&
        entity != 'highlights') {
      await tx.delete(
        'records',
        where: 'entity=? AND id=?',
        whereArgs: [entity, id],
      );
      return;
    }
    await tx.insert('records', {
      'entity': entity,
      'id': id,
      'payload': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (!preserveFile && entity == 'documents' && value['deleted_at'] != null) {
      await tx.delete('files', where: 'document_id=?', whereArgs: [id]);
    }
    if (value['deleted_at'] != null ||
        (entity == 'highlights' &&
            value['metadata_json']?['removed'] == true)) {
      return;
    }
    await tx.insert('search_index', {
      'record_key': '$entity:$id',
      'text': [
        value['title'],
        value['extracted_text'],
        value['body'],
        value['selected_text'],
        value['name'],
      ].whereType<String>().join(' '),
    });
  }

  Future<void> stage(
    String entity,
    Map<String, dynamic> record,
    Map<String, dynamic> operation,
  ) async {
    await db.transaction((tx) async {
      await writeRecord(tx, entity, record);
      await tx.insert('outbox', operation);
    });
  }

  Future<List<Map<String, dynamic>>> all(String entity) async =>
      (await db.query(
            'records',
            where: 'entity=?',
            whereArgs: [entity],
            orderBy: 'id DESC',
          ))
          .map(
            (row) =>
                jsonDecode(row['payload'] as String) as Map<String, dynamic>,
          )
          .where((value) => value['deleted_at'] == null)
          .toList();
  Future<Map<String, dynamic>?> get(String entity, int id) async {
    final rows = await db.query(
      'records',
      where: 'entity=? AND id=?',
      whereArgs: [entity, id],
    );
    if (rows.isEmpty) return null;
    final value =
        jsonDecode(rows.first['payload'] as String) as Map<String, dynamic>;
    return value['deleted_at'] == null ? value : null;
  }

  Future<void> remove(String entity, int id) async {
    await db.delete(
      'records',
      where: 'entity=? AND id=?',
      whereArgs: [entity, id],
    );
    await db.delete(
      'search_index',
      where: 'record_key=?',
      whereArgs: ['$entity:$id'],
    );
  }

  Future<List<Map<String, dynamic>>> search(String query) async {
    final tokens = RegExp(
      r'[\p{L}\p{N}]+',
      unicode: true,
    ).allMatches(query).map((m) => '"${m.group(0)}"*').join(' ');
    if (tokens.isEmpty) return [];
    final rows = await db.rawQuery(
      'SELECT record_key FROM search_index WHERE search_index MATCH ? LIMIT 50',
      [tokens],
    );
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      final key = (row['record_key'] as String).split(':');
      final record = await get(key[0], int.parse(key[1]));
      if (record != null) result.add({...record, 'entity': key[0]});
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> pending() =>
      db.query('outbox', orderBy: 'created_at ASC, rowid ASC');
  Future<void> file(int id, Uint8List bytes) => db
      .insert('files', {
        'document_id': id,
        'bytes': bytes,
      }, conflictAlgorithm: ConflictAlgorithm.replace)
      .then((_) {});
  Future<Uint8List?> cachedFile(int id) =>
      db.transaction((tx) => readFile(tx, id));

  static Future<Uint8List?> readFile(Transaction tx, int id) async {
    final size = await tx.rawQuery(
      'SELECT length(bytes) AS size FROM files WHERE document_id=?',
      [id],
    );
    if (size.isEmpty) return null;

    // Android cannot return a large BLOB in one CursorWindow row.
    const chunkSize = 512 * 1024;
    final bytes = Uint8List(size.single['size'] as int);
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final length = min(chunkSize, bytes.length - offset);
      final row = await tx.rawQuery(
        'SELECT substr(bytes, ?, ?) AS chunk FROM files WHERE document_id=?',
        [offset + 1, length, id],
      );
      bytes.setRange(offset, offset + length, row.single['chunk'] as Uint8List);
    }
    return bytes;
  }

  Future<String> identity(String entity, int id) async {
    await db.insert('identities', {
      'entity': entity,
      'id': id,
      'uuid': const Uuid().v4(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return (await db.query(
          'identities',
          where: 'entity=? AND id=?',
          whereArgs: [entity, id],
        )).single['uuid']
        as String;
  }

  // Stable document UUIDs survive local-to-cloud integer ID reconciliation.
  Future<Map<String, dynamic>?> readerPosition(int documentId) async {
    final uuid = await identity('documents', documentId);
    final value = await meta('reader_position:$uuid');
    if (value == null) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map<String, dynamic> ||
          decoded['passage_id'] is! String) {
        return null;
      }
      final fraction = decoded['fraction'];
      return {
        'passage_id': decoded['passage_id'],
        'fraction': fraction is num && fraction.isFinite
            ? fraction.toDouble().clamp(0.0, 1.0)
            : 0.0,
      };
    } on FormatException {
      return null;
    }
  }

  Future<void> saveReaderPosition(
    int documentId,
    Map<String, dynamic> position,
  ) async {
    final uuid = await identity('documents', documentId);
    await setMeta('reader_position:$uuid', jsonEncode(position));
  }

  Future<void> setActiveReader(int documentId) async =>
      setMeta('active_reader', await identity('documents', documentId));

  Future<Map<String, dynamic>?> activeReader() async {
    final uuid = await meta('active_reader');
    if (uuid == null) return null;
    final identities = await db.query(
      'identities',
      where: 'entity=? AND uuid=?',
      whereArgs: ['documents', uuid],
    );
    final doc = identities.isEmpty
        ? null
        : await get('documents', identities.single['id'] as int);
    if (doc == null) await setMeta('active_reader', null);
    return doc;
  }

  Future<String?> meta(String key) async {
    final rows = await db.query('metadata', where: 'key=?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.single['value'] as String?;
  }

  Future<void> setMeta(String key, String? value) async {
    if (value == null) {
      await db.delete('metadata', where: 'key=?', whereArgs: [key]);
    } else {
      await db.insert('metadata', {
        'key': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<String> workspaceId() async {
    final existing = await meta('workspace_id');
    if (existing != null) return existing;
    final uuid = const Uuid().v4();
    await setMeta('workspace_id', uuid);
    return uuid;
  }

  Future<Uint8List> exportArchive({
    Map<String, String> preferences = const {},
    List<String> pendingShares = const [],
  }) => LocalBackup.export(
    this,
    preferences: preferences,
    pendingShares: pendingShares,
  );
}
