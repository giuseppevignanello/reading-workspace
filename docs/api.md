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
- `GET|POST /notes`; POST supports `body,title?,document_id?,highlight_id?`.
- `PATCH|DELETE /notes/{id}`; PATCH requires `version,body`, optional `title`.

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
