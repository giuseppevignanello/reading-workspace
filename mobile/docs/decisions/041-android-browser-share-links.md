# 041 — Normalize Android browser link deliveries

Date: 2026-11-02

## Context

The user reports Chrome opening Android Reading Workspace without adding an
article, both from a closed app and an already running app. Pasted URLs work.
Inspection of the installed `receive_sharing_intent` 1.9.0 Android source shows
that it reads `EXTRA_TEXT` with `getStringExtra`, ignores `ClipData`, and prefers
`EXTRA_STREAM`'s local attachment path over the text when both are supplied.
These are supported failure paths; the user's exact intent was not recorded.

## Decision

Normalize `ACTION_SEND` before Flutter/plugin delivery in both `onCreate` and
`onNewIntent`. Read `EXTRA_TEXT` as `CharSequence`, then inspect ClipData text
and URI fields without opening content providers. Select link-bearing text,
convert it to a String, remove a preview stream only when an HTTP(S)
link is present, and deliver it as `text/plain`. Other intents and attachment-only
shares are unchanged. Keep the existing plugin, durable Dart URL inbox and
SQLite acknowledgement/deduplication flow.

Nonempty Dart payloads without a recognized link show a localized message;
an empty startup payload is normal. A no-op save or local sync must not erase
that error. The running app also shows a snackbar, including over a reader.

## Contracts and consequences

No package, app group, database/schema, HTTP API, UUID, locator, source,
annotation or pending-share storage format changes. Query text is preserved.
Selection is not fetch authorization: the existing SafeUrl/source download
validation still applies. There is no backend transport or background service.
Only single-link shares are supported; attachment imports use the file picker.

## Validation and limits

The standalone Java regression checks formatted CharSequence, caption/query
preservation, fallback candidate selection, malformed URLs, credentials and
local attachments. Flutter tests check cold/warm delivery, visible unsupported
payloads through resume, SQLite source/annotation preservation, durable inbox
acknowledgement and blocked backend transport. APK compilation checks native
integration. No device/emulator was connected: Chrome's actual intent contents,
OS delivery timing, release signing and phone acceptance remain unverified.
