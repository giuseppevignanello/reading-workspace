# 059 — Explicit native document sharing

Date: 2026-11-19

The share icon opens a destination choice (download or share), followed by the
same export format/content options. Reuse the existing read-only DocumentExport
projection and MIME mapping so references, saved-content semantics and download
verification remain consistent. Use share_plus for Android ACTION_SEND and iOS
UIActivityViewController instead of per-service SDKs or network integrations.
The native chooser determines compatible installed recipients. No delivery claim
is made from a successful share-sheet invocation.

Stage generated attachments in independent temporary subdirectories; retain
recent files after sheet dismissal so delayed consumers can still read them.
Remove staging directories older than a day on a later share. This avoids
overwriting concurrent exports or deleting an attachment immediately while a
receiver reads it, at the cost of temporary readable copies. Plugin/OS caches
and external recipient copies have separate lifetimes. Supply an on-screen
popover rectangle for iPad. Generation/native errors use the existing export
error UI; cancellation has no workspace effects.

No database migrations, UUID/Unicode locator changes, backend, authentication,
subscription checks or background jobs. All original sources and annotations
remain local and unchanged. Automated adapter/widget/domain checks do not
establish physical Android/iOS, recipient-app or store acceptance; see the
feature document for verification and limitations.
