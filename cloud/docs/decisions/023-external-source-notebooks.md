# 023 — External bibliographic sources and source notebooks

Date: 2026-10-30

Add a first-class document variant, `type: external`, for a paper book or another source the user has not imported. The versioned creation endpoint is `/api/v1/documents/external`, distinct from multipart original upload and URL capture. Retain ordinary owner/version/archive/reading fields, but no blob, synthetic source content or extraction job/status. Existing JSON-backed entity tables need no SQL schema migration.

External notes use the existing canonical note UUID and derived source notebook. Their provenance has `kind: external`, a stable `source_uuid` generated on the cloud document, bibliography and optional human-entered `location`. This variant deliberately has no quotation/hash/passage locator. Exclusive Unicode code-point locators remain reserved for exact source text. The independent mobile implementation uses the same provenance names, with its retained SQLite document identity as `source_uuid`; there is no source/build dependency between projects.

Shared attachments and attachment-time fallback snapshots continue to permit live edits and historical preservation without disconnected canonical copies. Subscription, ownership, CSRF, deletion and version conflicts apply as before. This extends ADR 004’s passage-only note creation. Automatic bibliography lookup, uploading a file onto an external source and mobile synchronization are deferred. Existing snapshot migration rejects the new document type; a future explicit adapter must add and verify the complete HTTP snapshot/acknowledgement contract before mobile transport can be enabled.
