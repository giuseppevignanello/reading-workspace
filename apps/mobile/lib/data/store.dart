import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

class LocalStore {
  final Database db;
  LocalStore(this.db);
  static Future<LocalStore> open(int userId, {String? databasePath}) async {
    final database = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'reading_$userId.db'),
      version: 1,
      onCreate: (db, version) async {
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
  }) async {
    final id = key ?? value['id'] as int;
    await tx.delete(
      'search_index',
      where: 'record_key=?',
      whereArgs: ['$entity:$id'],
    );
    if (value['deleted_at'] != null) {
      await tx.delete(
        'records',
        where: 'entity=? AND id=?',
        whereArgs: [entity, id],
      );
      if (entity == 'documents') {
        await tx.delete('files', where: 'document_id=?', whereArgs: [id]);
      }
      return;
    }
    await tx.insert('records', {
      'entity': entity,
      'id': id,
      'payload': jsonEncode(value),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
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
          .toList();
  Future<Map<String, dynamic>?> get(String entity, int id) async {
    final rows = await db.query(
      'records',
      where: 'entity=? AND id=?',
      whereArgs: [entity, id],
    );
    return rows.isEmpty ? null : jsonDecode(rows.first['payload'] as String);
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
  Future<Uint8List?> cachedFile(int id) async {
    final rows = await db.query(
      'files',
      where: 'document_id=?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : rows.first['bytes'] as Uint8List;
  }
}
