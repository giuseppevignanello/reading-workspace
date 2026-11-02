# API reference

Current boundary: the independent Python cloud project serves web/future API consumers. Every cloud content route requires authenticated ownership and an active subscription; account/export recovery is separate. Mobile is currently an independent standalone app with no usable API client. See [decision 022](decisions/022-python-and-independent-projects.md) and [snapshot/data transfer](features/local-cloud-migration.md).

Base path: `/api/v1`. IDs are positive integers; timestamps are ISO 8601 UTC JSON values. Ordinary entity endpoints return the entity directly; library lists return paginated JSON `{data,current_page,last_page,total,...}`; note/highlight/group lists return arrays. Mutations return 200/201, capture/upload/retry return 202, duplicate capture returns 200, deletion/logout return 204.

Errors: 401 unauthenticated, 403 missing AI consent, 404 absent/not-owned resource, 409 version/state conflict, 422 validation with `{message,errors}`, 429 rate/quota limit, 502 invalid/unavailable AI response, 503 provider not configured. Version conflicts include `{message,current}`. Do not automatically overwrite `current` with a draft.

## Authentication

- `POST /auth/register`: `name,email,password,password_confirmation,client`.
- `POST /auth/login`: `email,password,client`.
- `POST /auth/logout`.
- `GET /me`, `PATCH /me`: `name,locale,ai_consent`.
- `DELETE /me`: current `password`, permanent account deletion.

`client=web` uses database-backed sessions stateful session authentication. First get `/api/v1/auth/csrf`, then send decoded `XSRF-TOKEN` cookie as `X-XSRF-TOKEN`, with credentials included. `client=mobile` returns `{user,token}`; send `Authorization: Bearer token`. Bearer sessions are reserved for future explicitly integrated API consumers; the current mobile app cannot request them. Sessions expire after 30 days. Registration requires at least 12 password characters with letters and numbers.

## Capture and documents

- `POST /captures`: `{url,title?,collection_ids?:number[],tags?:string[]}`.
- `GET /captures/{id}` and `/captures/{id}/status`: full owned document with processing state.
- `GET /documents`: `page,type,reading_status,extraction_status,inbox,collection_id,tag_id,source,since,sort` (`captured_at`, `published_at`, `title`). Fifty per page; lists omit `passages`/`extracted_text`, which are loaded from the individual document endpoint.
- `POST /documents`: multipart `file`, optional `title`; PDF and UTF-8 TXT, at most configured size (20 MiB default).
- `GET /documents/{id}`, `PATCH /documents/{id}` (`version,title?,reading_status?,archived?,collection_ids?,tags?`), `DELETE /documents/{id}`.
- `GET /documents/{id}/file`: owned decrypted original, private/no-store.
- `POST /documents/{id}/archive` and `/retry-extraction`.

Extraction states: `queued,processing,ready,partial,failed,unsupported`. `archived` is a separate queue flag; reading states are `unread,reading,completed`. Original URL survives all extraction failures. Deleted captures can be restored by capturing the same normalized URL again.

## Progress and annotation locators

- `GET /documents/{id}/progress` returns `{progress_value,position_data_json,version}` (version zero before first save).
- `PUT /documents/{id}/progress`: `{version,progress_value:0..1,position_data_json:{passage_id?,page?}}`.
- `GET /highlights`, `GET|POST /documents/{id}/highlights`.
- `PATCH|DELETE /highlights/{id}`; PATCH supports `version,color,note_text`.
- `GET|POST /notes`; legacy POST supports `body,title?,document_id?,highlight_id?`. New passage notes also send `selected_text,locator_json:{passage_id,start,end}`; source ownership, exact Unicode text and bounds are verified, with the authoritative hash stored in `metadata_json.source_reference`. Create a writing draft with `{kind:"draft",body:"",title?}`; drafts use `metadata_json.kind="draft"` and have no source document relationship.
- `PATCH|DELETE /notes/{id}`; PATCH requires `version,body`, optional `title` for writing drafts only. Empty bodies are valid for writing drafts; source-note title changes are rejected. Provenance remains preserved.
- `POST /notes/{id}/entries` accepts `{version,note_id}` to append an owned source note to an owned writing draft. Requires an active subscription, returns the updated draft, rejects non-source/non-draft inputs (422), foreign IDs (404) and stale versions (409). Appends a live attachment to `metadata_json.references` without copying text into `draft.body`. The attachment uses the canonical note’s stable UUID `note_key` and retains `{title,original_url,content_hash,locator_json,note_body}` as fallback/provenance. New attachments omit `quoted_text`; the exact quotation remains in the canonical source note’s `metadata_json.source_reference`. Existing quotation snapshots remain preserved. Clients render the current canonical note body.
- Mobile inactive highlights (`metadata_json.removed=true`) remain in sync/export payloads and migration snapshots but are excluded from highlight listings and annotation search. Other highlights retain the existing API behavior.

Highlight creation: `{selected_text,locator_json:{passage_id,start,end},color?,note_text?}`. Offsets count Unicode code points, not UTF-16 units; end is exclusive. Server verifies exact selected text and stores `content_hash`. Documents expose `has_file` without exposing private storage keys. Article passage IDs are `pN`; extracted PDF passage IDs are `pageN`, with a one-based page field. Re-extraction can invalidate locators; clients must not render stale ranges over different text.

## Organization and search

`GET|POST /collections`, `PATCH|DELETE /collections/{id}`; create/update use `name,description?`. `GET|POST /tags` uses `name`. Collection/tag names are user-scoped. `GET|POST /search` requires `q` (1–200 characters) and returns `{documents,notes,highlights,collections,tags}`, limited to 50 per group. The Python baseline performs owner-scoped case-insensitive text matching. A PostgreSQL search index is provisioned for future query optimization; the current implementation does not claim production FTS scalability.

## Synchronization

`GET /sync?since=...&until=...&page=1` returns arrays for `documents,notes,highlights,reading_progress,collections,tags`, plus `cursor,page,last_page`. Documents paginate 10 rows and other sync entities 50 rows to bound payload size. Reuse the first response's `cursor` as `until` for later pages. Commit that cursor only after all pages finish. Omit `since` for initial sync. Tombstones contain `deleted_at`.

`POST /sync`: `{operations:[{id:UUID,type,payload}]}` (maximum 50), returns `{results:[{id,result}]}`. Supported operations: `capture,create_note,update_note,create_highlight,update_highlight,progress,archive,update_document,create_collection,update_collection,create_tag`. Update operations use `entity_id`; passage operations use `document_id`. Repeating an operation ID returns its original result. UUID identity must remain stable during network retries.

## AI, export, and health

- `POST /ai/ask`: `document_id,question,conversation_id?`.
- `POST /ai/summarize`: `document_id,conversation_id?`.
- `GET /ai/conversations/{id}`: owned conversation/messages.
- `GET /export`: downloadable JSON of user data and source-linked annotations/conversations; original binaries are downloaded separately.
- `GET /up`: FastAPI health endpoint, outside `/api/v1`.

AI returns `{conversation_id,kind,insufficient_evidence,message:{content,model_identifier,citations,token_usage_json,...}}`. Citations contain `document_id,content_hash,source_locator_json:{passage_id},quoted_text`. Every accepted quote matches an actual retrieved passage. This checks provenance, not whether the model's interpretation is correct.

Authentication has a durable per-IP limit of 20 attempts/minute. Authenticated writes share a 120/minute owner bucket, and AI has a separate monthly attempt quota. AI has a configurable monthly attempt quota; failures still consume attempts in PostgreSQL. Remote AI requires operator policy approval and user consent. No real provider keys or production prices are supplied.

## Subscription and migration additions

Auth user responses include `entitlement`. `GET /subscription` returns active/provider/kind/status/ends_at/cancel_at_period_end/retention_ends_at/manage_url and checkout availability. Content/extraction/search/sync/migration/AI routes return HTTP 402 `subscription_required` when inactive; authentication still returns 401. Account, billing activation/management and export/recovery remain available to the authenticated owner. `GET /export/files/{id}` allows explicit recovery without premium. See [billing contracts](features/subscriptions.md) and [migration payloads](features/local-cloud-migration.md).

AI accepts `document_id` or `document_ids` (1–10 distinct owned integers); conversation source scope is fixed. Citations keep document_id, original passage_id and content_hash. Every selected source must be readable and owned before any provider call.

### Portable note body formatting

Note and writing-document `body` remains a string; clients can store the small Markdown subset documented in [annotations](features/annotations.md). Existing POST/PATCH limits, version conflicts and authorization rules apply unchanged. Draft append copies the complete formatted body and the same string into reference `note_body`; sync/migration/export preserve it unchanged. This convention adds no HTML payload or source-locator transformation. Visual editing renders explicit text styles locally; HTML, images and link syntax remain literal.

Visual note editing retains the body-string contract. Create-and-add performs note POST/PATCH, optional draft POST, then the existing versioned entries POST; a created document is retained on append failure. Source notebooks omit quotations in presentation only. Client-only `open_passage_id` is a navigation hint using the existing locator, not a server field/progress update.


## Shared notes and duplication

Non-draft notes expose immutable `metadata_json.note_key` (UUID). PATCH source/standalone notes accepts `{version,body}` only; supplying a title is rejected. Drafts retain title/body editing. `references[].note_key` links to the canonical owned note; existing `note_body` and provenance are historical fallback snapshots. UUID keys pass unchanged through local snapshots, cloud migration results, sync and exports. A missing canonical note renders its retained snapshot as historical content; it never resolves another user's note.

`POST /notes/{id}/duplicate` accepts `{version,draft_id?,draft_version?,reference_index?}` and returns HTTP 201 `{note,draft}` (`draft` is null for a standalone duplicate). All fields naming a destination are required together. The source must be a non-draft note; a specified destination must be an owned draft with a matching attachment at its zero-based reference index. Source and destination versions must match (409 on stale versions); foreign source/destination records return 404. Invalid attachment/kind returns 422. The operation creates a fresh note/key preserving source provenance and, when requested, replaces exactly one destination attachment in the same transaction. The original note and all other references remain unchanged. Authentication and active subscription protect this endpoint like other cloud content routes.

Legacy unkeyed copies are adopted only by unique body/provenance match before a shared edit/duplication. Their stored text remains unchanged, with `legacy_embedded` marking the historical inserted block; clients present exact old blocks separately from authored prose. Draft edits retain prior raw text in `metadata_json.legacy_body`. Ambiguous snapshots remain historical (`historical_only`) and cannot become linked to another candidate after an edit/deletion. Rendering current shared content requires the canonical notes plus their reference keys; reading `note_body` alone is intentionally only snapshot recovery.


Document/reference presentation is note-only by default. See reference resolves canonical source-note provenance on demand, with source-passage navigation or a valid original URL. This control does not create a request or change stored annotation text when opened locally. Quotations are not inserted into authored bodies or duplicated by new attachment requests; old quotation-bearing references remain valid migration/export data.

### Note deletion and migration tombstones

`DELETE /notes/{id}` retains its existing authenticated, subscribed-owner soft-delete contract and returns 204. Clients confirm before issuing it. Historical writing-document reference snapshots remain available. Mobile anonymous deletion is local; reconciliation uses the full migration payload's optional `notes.deleted_at` (nullable date), existing UUID/remote identity and cloud-version fields, rather than a new operation type. A deleted note remains acknowledged in migration mappings/records and sync pulls with `deleted_at`; clients exclude it from normal note lists/search. Owned cloud tombstones cannot be resurrected by stale live snapshots: unchanged records receive the tombstone, edited records conflict. Repeated deleted snapshots acknowledge the same owned identity.

## Source deletion cascade and mobile tombstones — 2026-10-23

`DELETE /api/v1/documents/{id}` retains authentication, active-subscription and ownership requirements and returns 204. In the Python service it soft-deletes the source and owned notes/highlights/progress; independent drafts remain. Normal content routes hide tombstones. Encrypted originals remain in explicit owner recovery until account/retention deletion, preserving rollback during the backend cutover. Independent writing documents and historical reference snapshots survive. Missing/foreign IDs remain unavailable. Database cascades commit atomically; no filesystem removal occurs inside a transaction that may roll back.

Migration document/highlight payloads additionally accept nullable `deleted_at` dates. Document deletion markers still provide the normal document fields, stable UUID and optimistic cloud version; mobile sets `has_file=false` and supplies no original-file manifest entry after explicit local deletion. Complete resolves owned deleted document/highlight identities as well as notes, returns tombstones for stale unedited snapshots and rejects edited restoration with 409. Apply source cascades after batch relationships resolve; acknowledge every snapshot record before switching to sync. Writing-document deletion uses the existing note tombstone contract with `metadata_json.kind=draft`. Deletion markers/history are retained synchronization data, not secure physical erasure.

## Python cutover and recovery

`GET /export` includes tombstones and `legacy_recovery` entries from explicit previous-data import. `GET /export/recovery/{id}` downloads an owned recovery part (binary fragments concatenate in `part` order into the original UTF-8 recovery JSON; staging original entries are exact binary files). Recovery requires authentication but no active subscription. Old sessions are not reused. New cloud integer IDs have explicit mappings; stable source/note UUIDs and source representations survive. An occupied target rejects previous-data import. API startup never performs conversion.

`GET /api/v1/auth/csrf` replaces the previous framework-specific CSRF bootstrap. `rw_session` is HTTP-only; the readable XSRF cookie is sent as `X-XSRF-TOKEN`. Missing/mismatched tokens return 419. All cloud `/api/v1` paths retain their documented subscription and owner checks. Native billing refresh/webhooks return unavailable while mobile integration is deferred. No native store session is started.

## External bibliographic sources — 2026-10-30

`POST /api/v1/documents/external` accepts `{title, author?, citation?}` and returns 201 with `type: external`, `has_file: false`, ordinary document owner/version fields and `metadata_json: {citation, source_uuid}`. It creates no source text, file, extraction job/status or content hash. Title is nonblank; title/author are bounded to 255 Unicode code points and citation to 2,000.

`POST /notes` and versioned `PATCH /notes/{id}` accept `external_location` (up to 255 code points) for an owned external-source note. The server stamps the bibliography and stable source UUID into `{kind: external, source_uuid, title, author, citation, location}` provenance. No synthetic quotation/locator is accepted. Shared note keys, append/duplicate, historical copies, source cascades, JSON export, ownership/CSRF and active-subscription checks retain their contracts. External documents remain unsupported by the existing snapshot migration contract; no mobile sync is enabled. See [external sources](features/external-sources.md).
