# 058 — Open local documents through durable native receipts

Date: 2026-11-18

## Context

The existing Android receiver handles link shares, not file-manager Open with.
A 20 MiB original-file cap also excludes otherwise readable illustrated PDFs.
Temporary provider access can disappear before Flutter initializes.

## Decision

Register supported document types on Android/iOS. Copy a local document while
its URI/security-scoped grant is valid, stream with a 100 MiB byte cap, and retain
a native receipt before Flutter delivery. Reuse the durable channel with additive
file receipt fields; import only after workspace restoration. Acknowledge after
SQLite stores the original, then delete the staging copy. Store a delivery UUID
on the source to make interrupted acknowledgement replay idempotent. Each new
OS opening remains a new import, independent of filename equality.

iOS handles cold and warm scene URL contexts and preserves non-file plugin
handoffs. It coordinates provider reads and never writes the external original.
Android restricts implicit VIEW resolution to local schemes and supported MIME
types rather than becoming a browser or accepting every binary format.

Raise original-file policy to 100 MiB across all entry points. Keep EPUB/MOBI
expanded-content and image safeguards; the parsers and SQLite still allocate
whole-file data, so unlimited input is not appropriate without a later streaming
storage/parser redesign. The number is a pragmatic cap, not a measured universal
device capacity or a platform requirement.

## Consequences and limitations

No schema migration, installed identity/path changes, HTTP contracts or background
transport. Existing source/annotation UUIDs and code-point anchors remain intact.
Unacknowledged native copies are local staging, excluded from backups; a crash
between copy and receipt can leave an unused staging file. Provider copies run on serial native workers; Dart parsing still materializes
whole-file data and large documents can delay reader availability.
Device/OEM/file-provider delivery, memory acceptance, signed upgrades and iOS
compilation require separate native checks; syntax validation is not acceptance.
See capture.md and testing.md for observed validation.
