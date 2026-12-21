import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../audio/native_speech.dart';

import 'package:sqflite/sqflite.dart';

import 'store.dart';
import 'highlight_color.dart';
import 'api.dart';
import 'mode.dart';
import 'local_content.dart';
import 'shared_notes.dart';
import 'premium_sync.dart';

import 'package:uuid/uuid.dart';

class WorkspaceRepository {
  final WorkspaceApi api;
  final LocalStore store;
  bool syncing = false;
  String? syncError;
  WorkspaceMode mode = WorkspaceMode.local;
  CloudEntitlement? entitlement;
  int? _premiumOwner;
  final LocalContent content;
  WorkspaceRepository(this.api, this.store, {LocalContent? content})
    : content = content ?? LocalContent();
  bool get cloudActive =>
      mode == WorkspaceMode.synced &&
      entitlement?.active == true &&
      _premiumOwner != null &&
      api.token != null;

  void _disconnectSession() {
    mode = WorkspaceMode.local;
    entitlement = null;
    _premiumOwner = null;
    api.token = null;
    api.backendEnabled = false;
  }

  Future<void> restoreMode() async {
    // Keep database, originals, outbox and interrupted snapshots for recovery.
    _disconnectSession();
    syncError = null;
    await store.setMeta('mode', 'local');
  }

  Future<void> localOnly() async {
    if (syncing) throw StateError('Wait for the current sync to finish.');
    await NativeSpeech.stopAll();
    await restoreMode();
  }

  void editable() {
    if (syncing || mode == WorkspaceMode.migrating) {
      throw StateError(
        'Sync is running. Your local workspace is available when it finishes.',
      );
    }
  }

  Future<void> upgrade(int userId, Map<String, dynamic> access) async {
    if (_premiumOwner != userId || !api.backendEnabled || api.token == null) {
      throw StateError('Sign in to an existing Premium account first.');
    }
    entitlement = CloudEntitlement.fromJson(access);
    if (!entitlement!.active) {
      throw StateError('This account needs active Premium.');
    }
    await sync();
    if (syncError != null) throw StateError(syncError!);
  }

  Future<void> connectPremium(String email, String password) async {
    if (syncing) throw StateError('Sync is already running.');
    if (api.token != null) {
      throw StateError('Disconnect the current Premium session first.');
    }
    final session = await api.login(email, password);
    final user = session['user'] as Map<String, dynamic>;
    final userId = user['id'] as int;
    final access = user['entitlement'] as Map<String, dynamic>;
    if (!CloudEntitlement.fromJson(access).active) {
      throw StateError(
        'This account needs active Premium. Activate it on the website first.',
      );
    }
    final binding = jsonEncode({'origin': api.base!.origin, 'user_id': userId});
    final existing = await store.meta('premium_binding_v1');
    if (existing != null && existing != binding) {
      throw StateError(
        'This local workspace is linked to a different Premium account.',
      );
    }
    await store.setMeta('premium_binding_v1', binding);
    _premiumOwner = userId;
    api.token = session['token'] as String;
    api.backendEnabled = true;
    await upgrade(userId, access);
  }

  Future<Map<String, dynamic>> importLocal(
    Uint8List bytes,
    String filename, {
    String? deliveryId,
  }) async {
    editable();
    if (deliveryId != null) {
      for (final existing in await store.all('documents')) {
        if (existing['local_open_delivery_id'] == deliveryId) return existing;
      }
    }
    await invalidateSnapshot();
    if (bytes.length > LocalContent.maxFileBytes) {
      throw const FormatException('Files must be at most 100 MiB.');
    }
    if (!RegExp(
      r'\.(pdf|epub|mobi|txt)$',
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
          : filename.toLowerCase().endsWith('.mobi')
          ? 'mobi'
          : 'text',
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'reading_status': 'unread',
      'archived': false,
      'version': 1,
      'has_file': true,
      'local_dirty': true,
      'filename': filename,
      'local_open_delivery_id': ?deliveryId,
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
    if (current['featured_image']?['origin'] == 'manual') {
      LocalContent.fitImageBudget(
        (result['passages'] as List).cast<Map<String, dynamic>>(),
        maxCharacters: 3500000 - jsonEncode(current['featured_image']).length,
      );
    }
    await stage('update_document', 'documents', {
      ...current,
      ...result,
      if (current['featured_image']?['origin'] == 'manual')
        'featured_image': current['featured_image'],
      'extraction_error_code': null,
      'version': (current['version'] ?? 1) + 1,
    }, {});
  }

  /// Change artwork only; originals, extracted passages and locators stay intact.
  Future<void> setFeaturedImage(
    int id,
    Uint8List bytes,
    String filename,
  ) async {
    editable();
    if (bytes.isEmpty || bytes.length > LocalContent.imageLimit) {
      throw const FormatException('Images must be at most 2 MiB.');
    }
    final extension = filename.toLowerCase().split('.').last;
    final mime = LocalContent.imageMime('.$extension');
    if (mime == null) {
      throw const FormatException('Choose a PNG, JPEG, GIF or WebP image.');
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1200);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
    } catch (_) {
      throw const FormatException('Choose a PNG, JPEG, GIF or WebP image.');
    }
    final current = await store.get('documents', id);
    if (current == null) throw StateError('Source no longer exists.');
    final record = <String, dynamic>{
      ...current,
      'featured_image': {
        'alt': current['title'],
        'origin': 'manual',
        'data': 'data:$mime;base64,${base64Encode(bytes)}',
      },
      'version': (current['version'] ?? 1) + 1,
    };
    if (jsonEncode(record).length > 4000000) {
      throw const FormatException(
        'This image is too large for this source. Choose a smaller image.',
      );
    }
    await stage('update_document', 'documents', record, {});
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

  /// A bibliographic source, with no synthetic file, text or passage anchor.
  Future<Map<String, dynamic>> createExternalSource(
    String title, {
    String author = '',
    String citation = '',
  }) async {
    if (title.trim().isEmpty || title.trim().runes.length > 255) {
      throw ArgumentError('Choose a source title up to 255 characters.');
    }
    if (author.runes.length > 255 || citation.runes.length > 2000) {
      throw ArgumentError('Source details are too long.');
    }
    final record = <String, dynamic>{
      'id': temporaryId(),
      'title': title.trim(),
      'author': author.trim(),
      'type': 'external',
      'has_file': false,
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'reading_status': 'unread',
      'archived': false,
      'version': 1,
      'metadata_json': {'citation': citation.trim()},
    };
    await stage('create_document', 'documents', record, {});
    return record;
  }

  Future<Map<String, dynamic>> createNote(
    String body, {
    int? documentId,
    int? highlightId,
    Map<String, dynamic>? sourceReference,
    String? externalLocation,
  }) async {
    if (body.trim().isEmpty || body.runes.length > 100000) {
      throw ArgumentError('A note needs text up to 100000 characters.');
    }
    final source = documentId == null
        ? null
        : await store.get('documents', documentId);
    if (documentId != null && source == null) {
      throw StateError('Source is unavailable.');
    }
    if (source?['type'] == 'external') {
      if (sourceReference != null || highlightId != null) {
        throw ArgumentError('External sources cannot have passage anchors.');
      }
      if ((externalLocation ?? '').runes.length > 255) {
        throw ArgumentError('Source location is too long.');
      }
      sourceReference = {
        'kind': 'external',
        'source_uuid': await store.identity('documents', documentId!),
        'title': source!['title'],
        'author': source['author'],
        'citation': source['metadata_json']?['citation'],
        'location': externalLocation?.trim() ?? '',
      };
    } else if (sourceReference != null) {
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
    String? externalLocation,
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
    if (externalLocation != null) {
      if (metadata['source_reference']?['kind'] != 'external' ||
          externalLocation.runes.length > 255) {
        throw ArgumentError('Source location is too long.');
      }
      metadata['source_reference'] = {
        ...metadata['source_reference'] as Map,
        'location': externalLocation.trim(),
      };
    }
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
    await saveHighlight(documentId, text, locator);
  }

  /// Idempotent creation: repeating a selection never toggles an existing mark.
  Future<void> saveHighlight(
    int documentId,
    String text,
    Map<String, dynamic> locator,
  ) async {
    editable();
    final document = await store.get('documents', documentId);
    final passage = (document?['passages'] as List? ?? [])
        .where((p) => p['id'] == locator['passage_id'])
        .firstOrNull;
    final start = locator['start'], end = locator['end'];
    final runes = (passage?['text'] as String? ?? '').runes.toList();
    if (document == null ||
        document['deleted_at'] != null ||
        start is! int ||
        end is! int ||
        start < 0 ||
        end <= start ||
        end > runes.length ||
        String.fromCharCodes(runes.sublist(start, end)) != text ||
        (locator['content_hash'] != null &&
            locator['content_hash'] != document['content_hash'])) {
      throw ArgumentError('Selection does not match the source.');
    }
    final existing = (await store.all('highlights')).any(
      (h) =>
          h['document_id'] == documentId &&
          h['deleted_at'] == null &&
          h['metadata_json']?['removed'] != true &&
          h['locator_json']['passage_id'] == locator['passage_id'] &&
          h['locator_json']['start'] == start &&
          h['locator_json']['end'] == end,
    );
    if (existing) return;
    final color = HighlightColor.parse(
      await store.meta(HighlightColor.preferenceKey),
    );
    final payload = {
      'document_id': documentId,
      'selected_text': text,
      'locator_json': locator,
      'color': color.name,
    };
    await stage('create_highlight', 'highlights', {
      'id': temporaryId(),
      ...payload,
      'version': 1,
    }, payload);
  }

  Future<void> setHighlightColor(
    int documentId,
    List<int> ids,
    HighlightColor color,
  ) => _changeHighlights(documentId, ids, color: color);

  Future<void> removeHighlights(int documentId, List<int> ids) =>
      _changeHighlights(documentId, ids, remove: true);

  Future<void> _changeHighlights(
    int documentId,
    List<int> ids, {
    HighlightColor? color,
    bool remove = false,
  }) async {
    editable();
    if (ids.isNotEmpty) await invalidateSnapshot();
    await store.db.transaction((tx) async {
      // Read current versions inside the transaction; never overwrite a stale copy.
      final records = <Map<String, dynamic>>[];
      for (final id in ids.toSet()) {
        final rows = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: ['highlights', id],
        );
        if (rows.isEmpty) {
          throw StateError('This highlight changed. Select it again.');
        }
        final h = jsonDecode(
          rows.single['payload'] as String,
        ) as Map<String, dynamic>;
        if (h['document_id'] != documentId ||
            h['deleted_at'] != null ||
            h['metadata_json']?['removed'] == true) {
          throw StateError('This highlight changed. Select it again.');
        }
        records.add(h);
      }
      for (final h in records) {
        await store.writeRecord(tx, 'highlights', {
          ...h,
          'version': (h['version'] as int? ?? 0) + 1,
          'local_dirty': true,
          if (color != null) 'color': color.name,
          if (remove)
            'metadata_json': {...?h['metadata_json'] as Map?, 'removed': true},
        });
      }
      if (color != null) {
        await tx.insert('metadata', {
          'key': HighlightColor.preferenceKey,
          'value': color.name,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (records.isNotEmpty) {
        await tx.insert('metadata', {
          'key': 'dirty',
          'value': 'true',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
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

  Future<void> deleteDocument(Map<String, dynamic> document) async {
    editable();
    final id = document['id'] as int;
    await _articleJobs[id];
    editable();
    await NativeSpeech.stopAll();
    await invalidateSnapshot();
    await store.db.transaction((tx) async {
      final rows = await tx.query(
        'records',
        where: 'entity=? AND id=?',
        whereArgs: ['documents', id],
      );
      if (rows.isEmpty) throw StateError('Source is no longer available.');
      final current = Map<String, dynamic>.from(
        jsonDecode(rows.single['payload'] as String),
      );
      if (current['deleted_at'] != null ||
          current['version'] != document['version']) {
        throw StateError('Source changed; reopen it before deleting.');
      }
      final deleted = DateTime.now().toUtc().toIso8601String();
      final related = await tx.query(
        'records',
        where: 'entity IN (?, ?, ?)',
        whereArgs: ['notes', 'highlights', 'reading_progress'],
      );
      for (final row in related) {
        final record = Map<String, dynamic>.from(
          jsonDecode(row['payload'] as String),
        );
        if (record['document_id'] != id || record['deleted_at'] != null) {
          continue;
        }
        final entity = row['entity'] as String;
        if (entity == 'reading_progress') {
          await tx.delete(
            'records',
            where: 'entity=? AND id=?',
            whereArgs: [entity, row['id']],
          );
          await tx.delete(
            'search_index',
            where: 'record_key=?',
            whereArgs: ['$entity:${row['id']}'],
          );
        } else {
          await store.writeRecord(tx, entity, {
            ...record,
            if (entity == 'notes') 'deleted_at': deleted,
            if (entity == 'highlights')
              'metadata_json': {
                ...?record['metadata_json'] as Map?,
                'removed': true,
              },
            'local_dirty': true,
            'version': (record['version'] as int? ?? 1) + 1,
          });
        }
      }
      await store.writeRecord(
        tx,
        'documents',
        {
          ...current,
          'deleted_at': deleted,
          'has_file': false,
          'local_dirty': true,
          'version': (current['version'] as int? ?? 1) + 1,
        },
        preserveFile: (await tx.query(
          'metadata',
          where: 'key=?',
          whereArgs: ['premium_binding_v1'],
        )).isNotEmpty,
      );
      final uuid = (await tx.query(
        'identities',
        where: 'entity=? AND id=?',
        whereArgs: ['documents', id],
      )).single['uuid'];
      await tx.delete(
        'metadata',
        where: 'key IN (?, ?)',
        whereArgs: ['audio_position:$uuid', 'reader_position:$uuid'],
      );
      await tx.delete(
        'metadata',
        where: 'key=? AND value=?',
        whereArgs: ['active_reader', uuid],
      );
      await tx.insert('metadata', {
        'key': 'dirty',
        'value': 'true',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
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
    if (syncing) return;
    final owner = _premiumOwner;
    if (owner == null ||
        !api.backendEnabled ||
        api.token == null ||
        entitlement?.active != true) {
      _disconnectSession();
      return;
    }
    syncing = true;
    syncError = null;
    final previous = mode;
    try {
      final access = await api.call('subscription') as Map<String, dynamic>;
      entitlement = CloudEntitlement.fromJson(access);
      if (!entitlement!.active) {
        throw ApiFailure(402, 'This account needs active Premium.');
      }
      final initial = await store.meta('premium_acknowledged_v1') != 'true';
      mode = initial ? WorkspaceMode.migrating : WorkspaceMode.synced;
      if (await store.meta('premium_snapshot_v1') == null) {
        await _stageReadingPositions();
      }
      await PremiumSync(this, owner).run(initial: initial);
      await store.setMeta('premium_acknowledged_v1', 'true');
      mode = WorkspaceMode.synced;
    } catch (e) {
      mode = previous == WorkspaceMode.synced ? previous : WorkspaceMode.local;
      if (e is ApiFailure && (e.status == 401 || e.status == 402)) {
        _disconnectSession();
      }
      syncError = e.toString();
    } finally {
      syncing = false;
    }
  }

  Future<void> _stageReadingPositions() async {
    await store.db.transaction((tx) async {
      for (final identity in await tx.query(
        'identities',
        where: 'entity=?',
        whereArgs: ['documents'],
      )) {
        final id = identity['id'] as int;
        final uuid = identity['uuid'];
        final positions = await tx.query(
          'metadata',
          where: 'key IN (?, ?)',
          whereArgs: ['reader_position:$uuid', 'premium_position:$uuid'],
        );
        final values = {for (final row in positions) row['key']: row['value']};
        final raw = values['reader_position:$uuid'];
        if (raw is! String || raw == values['premium_position:$uuid']) continue;
        final docs = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: ['documents', id],
        );
        if (docs.isEmpty) continue;
        final doc = jsonDecode(docs.single['payload'] as String) as Map;
        if (doc['deleted_at'] != null) continue;
        final position = jsonDecode(raw) as Map;
        final passages = doc['passages'] as List? ?? [];
        final index = passages.indexWhere(
          (p) => p['id'] == position['passage_id'],
        );
        if (index < 0) continue;
        final fraction = (position['fraction'] as num? ?? 0).clamp(0, 1);
        final saved = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: ['reading_progress', id],
        );
        final prior = saved.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(saved.single['payload'] as String)
                  as Map<String, dynamic>;
        final value = prior['progress_value'] == 1
            ? 1.0
            : ((index + fraction) / passages.length).clamp(0, 0.999999);
        await store.writeRecord(tx, 'reading_progress', {
          ...prior,
          'id': id,
          'document_id': id,
          'version': prior['version'] ?? 0,
          'progress_value': value,
          'position_data_json': {
            'passage_id': position['passage_id'],
            'fraction': fraction,
          },
          'local_dirty': true,
        });
        await tx.insert('metadata', {
          'key': 'premium_position:$uuid',
          'value': raw,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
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
    final document = await store.get('documents', id);
    final remoteId = document?['premium_remote_id'];
    if (remoteId is! int) {
      throw StateError('This file is unavailable on the device.');
    }
    final bytes = await api.file(remoteId);
    await store.file(id, bytes);
    return bytes;
  }
}
