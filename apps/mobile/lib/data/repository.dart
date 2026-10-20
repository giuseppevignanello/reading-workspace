import 'dart:convert';
import 'dart:typed_data';

import '../audio/native_speech.dart';

import 'package:sqflite/sqflite.dart';

import 'store.dart';
import 'api.dart';
import 'mode.dart';
import 'local_content.dart';
import 'migration.dart';
import 'shared_notes.dart';

import 'package:uuid/uuid.dart';

class WorkspaceRepository {
  final WorkspaceApi api;
  final LocalStore store;
  bool syncing = false;
  String? syncError;
  WorkspaceMode mode = WorkspaceMode.local;
  CloudEntitlement? entitlement;
  final LocalContent content;
  WorkspaceRepository(this.api, this.store, {LocalContent? content})
    : content = content ?? LocalContent();
  bool get cloudActive {
    if (mode == WorkspaceMode.local || entitlement?.active != true) {
      api.backendEnabled = false;
      if (entitlement?.active != true) mode = WorkspaceMode.local;
      return false;
    }
    return true;
  }

  Future<void> restoreMode() async {
    final saved = await store.meta('entitlement');
    entitlement = saved == null
        ? null
        : CloudEntitlement.fromJson(jsonDecode(saved));
    mode = WorkspaceMode.values.byName(await store.meta('mode') ?? 'local');
    if (entitlement?.active != true) mode = WorkspaceMode.local;
    api.backendEnabled = cloudActive;
  }

  Future<void> localOnly() async {
    await NativeSpeech.stopAll();
    mode = WorkspaceMode.local;
    api.backendEnabled = false;
    await store.setMeta('mode', 'local');
  }

  void editable() {
    cloudActive;
    if (mode == WorkspaceMode.migrating) {
      throw StateError(
        'Migration is pending. Resume it or return to local mode before editing.',
      );
    }
  }

  bool _upgrading = false;
  Future<void> upgrade(int userId, Map<String, dynamic> access) async {
    await NativeSpeech.stopAll();
    if (_upgrading) throw StateError('Upgrade is already in progress.');
    _upgrading = true;
    try {
      final bound = await store.meta('cloud_user_id');
      if (bound != null && bound != '$userId') {
        throw StateError(
          'This workspace belongs to another account. Sign out before using a different account.',
        );
      }
      entitlement = CloudEntitlement.fromJson(access);
      if (entitlement?.active != true) {
        await localOnly();
        throw StateError(
          'An active subscription is required. Your local data is unchanged.',
        );
      }
      // Drain on-device jobs before disabling edits/freezing the snapshot.
      // New jobs may have arrived while an earlier download was pending.
      while (_articleJobs.isNotEmpty) {
        await Future.wait(_articleJobs.values.toList());
      }
      mode = WorkspaceMode.migrating;
      api.backendEnabled = true;
      await store.setMeta('entitlement', jsonEncode(entitlement!.toJson()));
      await store.setMeta('cloud_user_id', '$userId');
      await store.setMeta('mode', 'migrating');
      await WorkspaceMigrator(this).run();
    } finally {
      _upgrading = false;
    }
  }

  Future<Map<String, dynamic>> importLocal(
    Uint8List bytes,
    String filename,
  ) async {
    editable();
    await invalidateSnapshot();
    if (bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('Files must be at most 20 MiB.');
    }
    if (!RegExp(
      r'\.(pdf|epub|txt)$',
      caseSensitive: false,
    ).hasMatch(filename)) {
      throw const FormatException('Unsupported local file type.');
    }
    final id = temporaryId();
    final record = <String, dynamic>{
      'id': id,
      'title': filename,
      'type': filename.toLowerCase().endsWith('.pdf')
          ? 'pdf'
          : filename.toLowerCase().endsWith('.epub')
          ? 'epub'
          : 'text',
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'reading_status': 'unread',
      'archived': false,
      'version': 1,
      'has_file': true,
      'local_dirty': true,
      'filename': filename,
      'extraction_status': 'queued',
    };
    await store.db.transaction((tx) async {
      await store.writeRecord(tx, 'documents', record);
      await tx.insert('files', {'document_id': id, 'bytes': bytes});
      await tx.insert('metadata', {
        'key': 'dirty',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    try {
      record.addAll(await content.document(bytes, filename));
    } catch (e) {
      record.addAll({
        'extraction_status': 'failed',
        'extraction_error_code': e.toString(),
      });
    }
    await store.put('documents', record);
    return record;
  }

  Future<void> retryLocal(Map<String, dynamic> document) async {
    editable();
    document = (await store.get('documents', document['id'])) ?? document;
    final result = document['type'] == 'web_article'
        ? await content.article(document['original_url'])
        : await content.document(
            (await store.cachedFile(document['id']))!,
            document['filename'] ??
                document['metadata_json']?['local_snapshot']?['filename'] ??
                '${document['title']}.${document['type'] == 'text' ? 'txt' : document['type']}',
          );
    final current = await store.get('documents', document['id']);
    if (current == null) return;
    await stage('update_document', 'documents', {
      ...current,
      ...result,
      'extraction_error_code': null,
      'version': (current['version'] ?? 1) + 1,
    }, {});
  }

  int temporaryId() => -DateTime.now().microsecondsSinceEpoch;
  Future<void> invalidateSnapshot() async {
    if (mode == WorkspaceMode.local) {
      final snapshot = await store.meta('migration_snapshot');
      if (snapshot != null) {
        await store.setMeta('migration_recovery_snapshot', snapshot);
        await store.setMeta('migration_snapshot', null);
      }
    }
  }

  Future<void> stage(
    String type,
    String entity,
    Map<String, dynamic> record,
    Map<String, dynamic> payload,
  ) async {
    editable();
    await invalidateSnapshot();
    await store.db.transaction((tx) async {
      if (entity == 'notes' && type == 'update_note') {
        final rows = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: [entity, record['id']],
        );
        if (rows.isEmpty ||
            jsonDecode(rows.single['payload'] as String)['version'] !=
                record['version'] - 1) {
          throw StateError(
            'This document changed. Your edit has not been saved.',
          );
        }
      }
      await store.writeRecord(tx, entity, {...record, 'local_dirty': true});
      await tx.insert('metadata', {
        'key': 'dirty',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  final Map<int, Future<void>> _articleJobs = {};

  Future<void> prepareArticle(int id) => _articleJobs.putIfAbsent(id, () async {
    try {
      final doc = await store.get('documents', id);
      if (doc == null) return;
      try {
        await retryLocal(doc);
      } catch (e) {
        final current = await store.get('documents', id);
        if (current != null) {
          await store.put('documents', {
            ...current,
            'extraction_status': 'failed',
            'extraction_error_code': e.toString(),
          });
        }
      }
    } finally {
      _articleJobs.remove(id);
    }
  });

  Future<Map<String, dynamic>> capture(
    String url, {
    bool extract = true,
    bool reuseExisting = false,
    List<String> tags = const [],
    List<int> collectionIds = const [],
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !LocalContent.supportedUrl(uri)) {
      throw ArgumentError('Enter a valid HTTP or HTTPS URL');
    }
    if (reuseExisting) {
      final existing = (await store.all('documents'))
          .where(
            (doc) => doc['type'] == 'web_article' && doc['original_url'] == url,
          )
          .firstOrNull;
      if (existing != null) return existing;
    }
    final record = {
      'id': temporaryId(),
      'title': uri.host,
      'type': 'web_article',
      'original_url': url,
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'extraction_status': 'queued',
      'reading_status': 'unread',
      'version': 1,
      'archived': false,
    };
    await stage('capture', 'documents', record, {
      'url': url,
      'tags': tags,
      'collection_ids': collectionIds,
    });
    await organize(record, collectionIds, tags);
    if (extract) await prepareArticle(record['id'] as int);
    return (await store.get('documents', record['id'] as int))!;
  }

  Future<Map<String, dynamic>> createNote(
    String body, {
    int? documentId,
    int? highlightId,
    Map<String, dynamic>? sourceReference,
  }) async {
    if (sourceReference != null) {
      final doc = documentId == null
          ? null
          : await store.get('documents', documentId);
      final locator = sourceReference['locator_json'];
      final passages = doc?['passages'] as List? ?? [];
      final matches = passages.where((p) => p['id'] == locator?['passage_id']);
      final start = locator?['start'], end = locator?['end'];
      if (matches.isEmpty ||
          start is! int ||
          end is! int ||
          start < 0 ||
          end <= start) {
        throw ArgumentError('Select a passage in this source.');
      }
      final chars = (matches.first['text'] as String).runes.toList();
      if (end > chars.length ||
          String.fromCharCodes(chars.sublist(start, end)) !=
              sourceReference['quoted_text']) {
        throw ArgumentError('Selection does not match the source.');
      }
      sourceReference = {
        ...sourceReference,
        'title': doc!['title'],
        'original_url': doc['original_url'],
        'content_hash': doc['content_hash'],
        'locator_json': {
          ...locator as Map,
          'content_hash': doc['content_hash'],
        },
      };
    }
    final payload = {
      'body': body,
      'document_id': ?documentId,
      'highlight_id': ?highlightId,
      'metadata_json': {
        'note_key': const Uuid().v4(),
        'source_reference': ?sourceReference,
      },
    };
    final record = <String, dynamic>{
      'id': temporaryId(),
      ...payload,
      'version': 1,
    };
    await stage('create_note', 'notes', record, payload);
    return record;
  }

  Future<Map<String, dynamic>> createDraft({
    String title = 'Untitled document',
  }) async {
    if (title.trim().isEmpty || title.runes.length > 255) {
      throw ArgumentError('Choose a document title up to 255 characters.');
    }
    final record = <String, dynamic>{
      'id': temporaryId(),
      'title': title.trim(),
      'body': '',
      'metadata_json': {'kind': 'draft', 'references': []},
      'version': 1,
    };
    await stage('create_note', 'notes', record, {});
    return record;
  }

  Future<void> deleteNote(Map<String, dynamic> note) async {
    editable();
    final current = await store.get('notes', note['id']);
    if (current == null || current['version'] != note['version']) {
      throw StateError('Note changed; reopen it before deleting.');
    }
    if (current['metadata_json']?['kind'] == 'draft') {
      throw ArgumentError('Choose a note, not a writing document.');
    }
    final metadata = <String, dynamic>{...?current['metadata_json'] as Map?};
    metadata['note_key'] ??= const Uuid().v4();
    await adoptLegacyAttachments({...current, 'metadata_json': metadata});
    // Keep the complete tombstone in snapshots until cloud acknowledgement.
    await stage('update_note', 'notes', {
      ...current,
      'metadata_json': metadata,
      'deleted_at': DateTime.now().toUtc().toIso8601String(),
      'version': current['version'] + 1,
    }, {});
  }

  Future<void> updateNote(
    Map<String, dynamic> note,
    String body, {
    String? title,
  }) async {
    final current = await store.get('notes', note['id']);
    if (current == null || current['version'] != note['version']) {
      throw StateError(
        'This document changed. Your edit has not been saved; copy it before reopening.',
      );
    }
    if (current['metadata_json']?['kind'] != 'draft' && body.trim().isEmpty) {
      throw ArgumentError('A note needs text.');
    }
    if (title != null && title.runes.length > 255) {
      throw ArgumentError('Title is too long.');
    }
    if (body.runes.length > 100000) {
      throw ArgumentError('Document is too long.');
    }
    if (current['metadata_json']?['kind'] != 'draft' && title != null) {
      throw ArgumentError('Notes are edited by content only.');
    }
    final metadata = Map<String, dynamic>.from(current['metadata_json'] ?? {});
    if (metadata['kind'] != 'draft') {
      metadata['note_key'] ??= await store.identity('notes', current['id']);
      await adoptLegacyAttachments({...current, 'metadata_json': metadata});
    } else {
      metadata['legacy_body'] ??= current['body'];
      metadata['references'] = [
        for (final ref in metadata['references'] as List? ?? [])
          {...ref as Map, 'legacy_embedded': false},
      ];
    }
    await stage('update_note', 'notes', {
      ...current,
      'metadata_json': metadata,
      'body': body,
      'title': ?title,
      'version': current['version'] + 1,
    }, {});
  }

  Future<void> appendSourceNote(
    Map<String, dynamic> draft,
    Map<String, dynamic> note,
  ) async {
    final current = await store.get('notes', draft['id']);
    final sourceNote = await store.get('notes', note['id']);
    if (current == null ||
        sourceNote == null ||
        current['metadata_json']?['kind'] != 'draft' ||
        sourceNote['document_id'] == null) {
      throw ArgumentError('Choose a source note and a draft.');
    }
    if (current['version'] != draft['version']) {
      throw StateError('Draft changed; choose it again.');
    }
    final source = await store.get('documents', sourceNote['document_id']);
    if (source == null) throw StateError('Source is unavailable.');
    final reference = <String, dynamic>{
      ...?sourceNote['metadata_json']?['source_reference']
          as Map<String, dynamic>?,
      'title':
          sourceNote['metadata_json']?['source_reference']?['title'] ??
          source['title'],
      'original_url':
          sourceNote['metadata_json']?['source_reference']?['original_url'] ??
          source['original_url'],
      'content_hash':
          sourceNote['metadata_json']?['source_reference']?['content_hash'] ??
          source['content_hash'],
      'note_body': sourceNote['body'],
    };
    final noteKey =
        sourceNote['metadata_json']?['note_key'] ??
        await store.identity('notes', sourceNote['id']);
    if (sourceNote['metadata_json']?['note_key'] == null) {
      await stage('update_note', 'notes', {
        ...sourceNote,
        'version': sourceNote['version'] + 1,
        'metadata_json': {
          ...?sourceNote['metadata_json'] as Map?,
          'note_key': noteKey,
        },
      }, {});
    }
    reference.remove('quoted_text');
    reference['note_key'] = noteKey;
    if ((current['metadata_json']?['references'] as List? ?? []).any(
      (r) => r['note_key'] == noteKey,
    )) {
      return;
    }
    await stage('update_note', 'notes', {
      ...current,
      'version': current['version'] + 1,
      'metadata_json': {
        ...current['metadata_json'] as Map,
        'references': [
          ...?current['metadata_json']?['references'] as List?,
          reference,
        ],
      },
    }, {});
  }

  Future<void> adoptLegacyAttachments(Map<String, dynamic> note) async {
    final all = await store.all('notes');
    for (final draft in all.where(
      (n) => n['metadata_json']?['kind'] == 'draft',
    )) {
      var changed = false;
      final refs = [
        for (final raw in draft['metadata_json']?['references'] as List? ?? [])
          Map<String, dynamic>.from(raw),
      ];
      for (final ref in refs) {
        if (ref['note_key'] != null ||
            ref['historical_only'] == true ||
            !legacyNoteMatches(ref, note)) {
          continue;
        }
        final matches = all.where((n) => legacyNoteMatches(ref, n)).toList();
        if (matches.length == 1 && matches.single['id'] == note['id']) {
          ref['note_key'] = note['metadata_json']['note_key'];
          ref['legacy_embedded'] = true;
        } else {
          ref['historical_only'] = true;
        }
        changed = true;
      }
      if (changed) {
        await stage('update_note', 'notes', {
          ...draft,
          'version': draft['version'] + 1,
          'metadata_json': {
            ...draft['metadata_json'] as Map,
            'references': refs,
          },
        }, {});
      }
    }
  }

  Future<Map<String, dynamic>> duplicateNote(
    Map<String, dynamic> note, {
    Map<String, dynamic>? draft,
    int? referenceIndex,
    String? body,
  }) async {
    editable();
    if (body != null && (body.trim().isEmpty || body.runes.length > 100000)) {
      throw ArgumentError('A note needs text up to 100000 characters.');
    }
    final current = await store.get('notes', note['id']);
    if (current == null || current['version'] != note['version']) {
      throw StateError('Note changed; reopen it.');
    }
    if (current['metadata_json']?['kind'] == 'draft') {
      throw ArgumentError('Choose a note.');
    }
    Map<String, dynamic>? destination;
    List<Map<String, dynamic>>? refs;
    if (draft != null) {
      destination = await store.get('notes', draft['id']);
      if (destination == null || destination['version'] != draft['version']) {
        throw StateError('Document changed; reopen it.');
      }
      refs = [
        for (final ref
            in destination['metadata_json']?['references'] as List? ?? [])
          Map<String, dynamic>.from(ref),
      ];
      if (referenceIndex == null ||
          referenceIndex < 0 ||
          referenceIndex >= refs.length ||
          attachedNote(refs[referenceIndex], await store.all('notes'))?['id'] !=
              current['id']) {
        throw ArgumentError('Attachment does not match the note.');
      }
    }
    final key =
        current['metadata_json']?['note_key'] ??
        await store.identity('notes', current['id']);
    if (current['metadata_json']?['note_key'] == null) {
      await stage('update_note', 'notes', {
        ...current,
        'version': current['version'] + 1,
        'metadata_json': {
          ...?current['metadata_json'] as Map?,
          'note_key': key,
        },
      }, {});
    }
    await adoptLegacyAttachments({
      ...current,
      'metadata_json': {...?current['metadata_json'] as Map?, 'note_key': key},
    });
    if (destination != null) {
      destination = await store.get('notes', destination['id']);
      refs = [
        for (final ref
            in destination!['metadata_json']?['references'] as List? ?? [])
          Map<String, dynamic>.from(ref),
      ];
    }
    final copy = <String, dynamic>{
      'id': temporaryId(),
      'body': body ?? current['body'],
      'version': 1,
      'document_id': ?current['document_id'],
      'highlight_id': ?current['highlight_id'],
      'metadata_json': {
        'note_key': const Uuid().v4(),
        if (current['metadata_json']?['source_reference'] != null)
          'source_reference': current['metadata_json']['source_reference'],
      },
    };
    await invalidateSnapshot();
    final target = destination;
    final sourceVersion =
        current['version'] +
        (current['metadata_json']?['note_key'] == null ? 1 : 0);
    await store.db.transaction((tx) async {
      final sourceRows = await tx.query(
        'records',
        where: 'entity=? AND id=?',
        whereArgs: ['notes', current['id']],
      );
      if (sourceRows.isEmpty ||
          jsonDecode(sourceRows.single['payload'] as String)['version'] !=
              sourceVersion) {
        throw StateError('Note changed; reopen it.');
      }
      // Recheck the target inside the same transaction as cloning/relinking.
      if (target != null) {
        final rows = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: ['notes', target['id']],
        );
        if (jsonDecode(rows.single['payload'] as String)['version'] !=
            target['version']) {
          throw StateError('Document changed; reopen it.');
        }
        refs![referenceIndex!] = {
          ...refs[referenceIndex],
          'note_key': copy['metadata_json']['note_key'],
        };
        await store.writeRecord(tx, 'notes', {
          ...target,
          'version': target['version'] + 1,
          'local_dirty': true,
          'metadata_json': {
            ...target['metadata_json'] as Map,
            'references': refs,
          },
        });
      }
      await store.writeRecord(tx, 'notes', {...copy, 'local_dirty': true});
      await tx.insert('metadata', {
        'key': 'dirty',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    return copy;
  }

  Future<void> highlight(
    int documentId,
    String text,
    Map<String, dynamic> locator,
  ) async {
    final matches = (await store.all('highlights')).where(
      (h) =>
          h['document_id'] == documentId &&
          h['metadata_json']?['removed'] != true &&
          h['selected_text'] == text &&
          h['locator_json']['passage_id'] == locator['passage_id'] &&
          h['locator_json']['start'] == locator['start'] &&
          h['locator_json']['end'] == locator['end'],
    );
    if (matches.isNotEmpty) {
      editable();
      await invalidateSnapshot();
      await store.db.transaction((tx) async {
        for (final h in matches) {
          await store.writeRecord(tx, 'highlights', {
            ...h,
            'version': h['version'] + 1,
            'local_dirty': true,
            'metadata_json': {...?h['metadata_json'] as Map?, 'removed': true},
          });
        }
        await tx.insert('metadata', {
          'key': 'dirty',
          'value': 'true',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
      return;
    }
    final payload = {
      'document_id': documentId,
      'selected_text': text,
      'locator_json': locator,
      'color': 'yellow',
    };
    await stage('create_highlight', 'highlights', {
      'id': temporaryId(),
      ...payload,
      'version': 1,
    }, payload);
  }

  Future<void> progress(int documentId, String passage, double value) async {
    final previous = await store.get('reading_progress', documentId);
    final payload = {
      'document_id': documentId,
      'version': previous?['version'] ?? 0,
      'progress_value': value,
      'position_data_json': {'passage_id': passage},
    };
    await stage('progress', 'reading_progress', {
      ...?previous,
      'id': documentId,
      ...payload,
      'version': (payload['version'] as int) + 1,
    }, payload);
    final doc = await store.get('documents', documentId);
    if (doc != null) {
      await store.put('documents', {
        ...doc,
        'local_dirty': true,
        'reading_status': value == 1 ? 'completed' : 'reading',
      });
    }
  }

  Future<void> archive(Map<String, dynamic> doc) => stage(
    'archive',
    'documents',
    {...doc, 'archived': true},
    {'entity_id': doc['id']},
  );
  Future<void> createCollection(String name) => stage(
    'create_collection',
    'collections',
    {'id': temporaryId(), 'name': name},
    {'name': name},
  );
  Future<void> organize(
    Map<String, dynamic> doc,
    List<int> ids,
    List<String> tags,
  ) async {
    final groups = await store.all('collections');
    final allTags = await store.all('tags');
    final selectedTags = <Map<String, dynamic>>[];
    for (final name in tags) {
      final existing = allTags.where((t) => t['name'] == name);
      final tag = existing.isNotEmpty
          ? existing.first
          : <String, dynamic>{'id': temporaryId(), 'name': name};
      await store.put('tags', tag);
      selectedTags.add(tag);
    }
    await stage(
      'update_document',
      'documents',
      {
        ...doc,
        'version': doc['version'] + 1,
        'collections': groups.where((g) => ids.contains(g['id'])).toList(),
        'tags': selectedTags,
      },
      {
        'entity_id': doc['id'],
        'version': doc['version'],
        'collection_ids': ids,
        'tags': tags,
      },
    );
  }

  Future<void> annotateHighlight(Map<String, dynamic> h, String text) => stage(
    'update_highlight',
    'highlights',
    {...h, 'version': h['version'] + 1, 'note_text': text},
    {'entity_id': h['id'], 'version': h['version'], 'note_text': text},
  );
  Future<void> sync() async {
    if (syncing || _upgrading || !cloudActive || _articleJobs.isNotEmpty) {
      return;
    }
    api.backendEnabled = true;
    syncing = true;
    syncError = null;
    try {
      if (mode == WorkspaceMode.migrating ||
          await store.meta('dirty') == 'true') {
        mode = WorkspaceMode.migrating;
        await store.setMeta('mode', 'migrating');
        await WorkspaceMigrator(this).run();
      }
      final access = Map<String, dynamic>.from(await api.call('subscription'));
      entitlement = CloudEntitlement.fromJson(access);
      await store.setMeta('entitlement', jsonEncode(entitlement!.toJson()));
      if (!entitlement!.active) {
        await localOnly();
        return;
      }
      for (final operation in await store.pending()) {
        final latest = (await store.db.query(
          'outbox',
          where: 'id=?',
          whereArgs: [operation['id']],
        )).first;
        if (latest['current'] != null) {
          syncError = 'An edit needs your review in the outbox.';
          break;
        }
        try {
          final response = await api.call(
            'sync',
            method: 'POST',
            body: {
              'operations': [
                {
                  'id': latest['id'],
                  'type': latest['type'],
                  'payload': jsonDecode(latest['payload'] as String),
                },
              ],
            },
          );
          final result = Map<String, dynamic>.from(
            response['results'][0]['result'],
          );
          final entity = latest['entity'] as String;
          final localId = latest['local_id'] as int;
          final key = entity == 'reading_progress'
              ? result['document_id'] as int
              : result['id'] as int;
          final further = (await store.pending()).any(
            (op) =>
                op['id'] != latest['id'] &&
                op['entity'] == entity &&
                op['local_id'] == localId,
          );
          final optimistic = further ? await store.get(entity, localId) : null;
          await store.put(
            entity,
            optimistic == null ? result : {...optimistic, 'id': key},
            key: key,
          );
          if (localId != key) {
            await store.remove(entity, localId);
            await remap(entity, localId, key);
          }
          await store.db.delete(
            'outbox',
            where: 'id=?',
            whereArgs: [latest['id']],
          );
        } catch (e) {
          await store.db.update(
            'outbox',
            {
              'error': e.toString(),
              'current': e is ApiFailure && e.current != null
                  ? jsonEncode(e.current)
                  : null,
            },
            where: 'id=?',
            whereArgs: [latest['id']],
          );
          syncError = e.toString();
          break;
        }
      }
      final pending = await store.pending();
      final metadata = await store.db.query(
        'metadata',
        where: 'key=?',
        whereArgs: ['sync_cursor'],
      );
      final since = metadata.isEmpty ? null : metadata.first['value'] as String;
      String? until;
      int page = 1, lastPage = 1;
      do {
        final query = {'page': '$page', 'since': ?since, 'until': ?until};
        final response = await api.call(
          'sync?${Uri(queryParameters: query).query}',
        );
        until = response['cursor'];
        lastPage = response['last_page'] ?? 1;
        for (final entity in [
          'documents',
          'notes',
          'highlights',
          'reading_progress',
          'collections',
          'tags',
        ]) {
          for (final value in response[entity] as List) {
            final record = Map<String, dynamic>.from(value);
            final key = entity == 'reading_progress'
                ? record['document_id'] as int
                : record['id'] as int;
            if (pending.any(
              (op) => op['entity'] == entity && op['local_id'] == key,
            )) {
              continue;
            }
            await store.put(entity, {
              ...record,
              'cloud_version': record['version'],
              'remote_id': record['id'],
              'local_dirty': false,
            }, key: key);
          }
        }
        for (final doc in await store.all('documents')) {
          if (doc['has_file'] == true &&
              await store.cachedFile(doc['id']) == null) {
            await download(doc['id']);
          }
        }
        page++;
      } while (page <= lastPage);
      // Only advance the watermark after every page has been applied. Inclusive second boundaries are safely replayed.
      await store.db.insert('metadata', {
        'key': 'sync_cursor',
        'value': until,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      syncError = e.toString();
      if (e is ApiFailure && e.status == 402) await localOnly();
    } finally {
      syncing = false;
    }
  }

  Future<void> remap(String entity, int oldId, int newId) async {
    for (final op in await store.pending()) {
      final payload = Map<String, dynamic>.from(
        jsonDecode(op['payload'] as String),
      );
      if (entity == 'documents' && payload['document_id'] == oldId) {
        payload['document_id'] = newId;
      }
      if (entity == 'highlights' && payload['highlight_id'] == oldId) {
        payload['highlight_id'] = newId;
      }
      if (op['entity'] == entity && payload['entity_id'] == oldId) {
        payload['entity_id'] = newId;
      }
      if (entity == 'collections' && payload['collection_ids'] is List) {
        payload['collection_ids'] = (payload['collection_ids'] as List)
            .map((v) => v == oldId ? newId : v)
            .toList();
      }
      await store.db.update(
        'outbox',
        {
          'payload': jsonEncode(payload),
          if ((op['entity'] == entity ||
                  (entity == 'documents' &&
                      op['entity'] == 'reading_progress')) &&
              op['local_id'] == oldId)
            'local_id': newId,
        },
        where: 'id=?',
        whereArgs: [op['id']],
      );
    }
    if (entity == 'documents') {
      for (final type in ['notes', 'highlights', 'reading_progress']) {
        for (final record in await store.all(type)) {
          if (record['document_id'] == oldId) {
            await store.put(type, {
              ...record,
              'document_id': newId,
            }, key: type == 'reading_progress' ? newId : null);
            if (type == 'reading_progress') {
              await store.remove(type, oldId);
            }
          }
        }
      }
    }
  }

  Future<void> resolveConflict(Map<String, dynamic> operation) async {
    final current = jsonDecode(operation['current'] as String);
    final payload = jsonDecode(operation['payload'] as String);
    payload['version'] = current['version'];
    await store.db.update(
      'outbox',
      {'payload': jsonEncode(payload), 'current': null, 'error': null},
      where: 'id=?',
      whereArgs: [operation['id']],
    );
  }

  Future<Uint8List> download(int id) async {
    final cached = await store.cachedFile(id);
    if (cached != null) return cached;
    if (!cloudActive) {
      throw StateError('This original file has not been saved on this device.');
    }
    final bytes = await api.file(id);
    await store.file(id, bytes);
    return bytes;
  }
}
