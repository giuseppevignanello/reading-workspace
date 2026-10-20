# API reference

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


Base path: `/api/v1`. IDs are positive integers; timestamps are ISO 8601 UTC JSON values. Ordinary entity endpoints return the entity directly; library lists return Laravel pagination `{data,current_page,last_page,total,...}`; note/highlight/group lists return arrays. Mutations return 200/201, capture/upload/retry return 202, duplicate capture returns 200, deletion/logout return 204.

Errors: 401 unauthenticated, 403 missing AI consent, 404 absent/not-owned resource, 409 version/state conflict, 422 validation with `{message,errors}`, 429 rate/quota limit, 502 invalid/unavailable AI response, 503 provider not configured. Version conflicts include `{message,current}`. Do not automatically overwrite `current` with a draft.

## Authentication

- `POST /auth/register`: `name,email,password,password_confirmation,client`.
- `POST /auth/login`: `email,password,client`.
- `POST /auth/logout`.
- `GET /me`, `PATCH /me`: `name,locale,ai_consent`.
- `DELETE /me`: current `password`, permanent account deletion.

`client=web` uses Sanctum stateful session authentication. First get `/sanctum/csrf-cookie`, then send decoded `XSRF-TOKEN` cookie as `X-XSRF-TOKEN`, with credentials included. `client=mobile` returns `{user,token}`; send `Authorization: Bearer token`. Mobile tokens expire after 30 days. Registration requires at least 12 password characters with letters and numbers.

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

`GET|POST /collections`, `PATCH|DELETE /collections/{id}`; create/update use `name,description?`. `GET|POST /tags` uses `name`. Collection/tag names are user-scoped. `GET|POST /search` requires `q` (1–200 characters) and returns `{documents,notes,highlights,collections,tags}`, limited to 50 per group. PostgreSQL searches document title/text using FTS; annotation/group matches use parameterized text predicates. SQLite tests use the development fallback, not production FTS proof.

## Synchronization

`GET /sync?since=...&until=...&page=1` returns arrays for `documents,notes,highlights,reading_progress,collections,tags`, plus `cursor,page,last_page`. Documents paginate 10 rows and other sync entities 50 rows to bound payload size. Reuse the first response's `cursor` as `until` for later pages. Commit that cursor only after all pages finish. Omit `since` for initial sync. Tombstones contain `deleted_at`.

`POST /sync`: `{operations:[{id:UUID,type,payload}]}` (maximum 50), returns `{results:[{id,result}]}`. Supported operations: `capture,create_note,update_note,create_highlight,update_highlight,progress,archive,update_document,create_collection,update_collection,create_tag`. Update operations use `entity_id`; passage operations use `document_id`. Repeating an operation ID returns its original result. UUID identity must remain stable during network retries.

## AI, export, and health

- `POST /ai/ask`: `document_id,question,conversation_id?`.
- `POST /ai/summarize`: `document_id,conversation_id?`.
- `GET /ai/conversations/{id}`: owned conversation/messages.
- `GET /export`: downloadable JSON of user data and source-linked annotations/conversations; original binaries are downloaded separately.
- `GET /up`: Laravel health endpoint, outside `/api/v1`.

AI returns `{conversation_id,kind,insufficient_evidence,message:{content,model_identifier,citations,token_usage_json,...}}`. Citations contain `document_id,content_hash,source_locator_json:{passage_id},quoted_text`. Every accepted quote matches an actual retrieved passage. This checks provenance, not whether the model's interpretation is correct.

Login, capture, upload, sync, retry, and AI routes have distinct rate limits in `routes/api.php`. AI has a configurable monthly attempt quota; failures still consume attempts in PostgreSQL. Remote AI requires operator policy approval and user consent. No real provider keys or production prices are supplied.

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
