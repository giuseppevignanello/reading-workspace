# 048 — Persist Android shares before Flutter delivery

Date: 2026-11-14

## Context

The user still reports browser sharing reopening the previous reader without
saving an article after the format corrections, and requests an Instapaper-like
flow. Its [public Android guide](https://instapaper.zendesk.com/hc/en-us/articles/30080720739853-Instapaper-for-Android-Getting-started)
documents Share → choose Instapaper; its internal receiver is not public here.

Inspection of receive_sharing_intent 1.9.0 shows `onNewIntent` stores warm media
in `latestMedia` and emits only to the current event sink. `onListen` does not
replay it and `getInitialMedia` returns `initialMedia`, not `latestMedia`.
Therefore delivery while Flutter is starting/resubscribing can be lost. Format
normalization and tests sending only after subscription cannot close this gap.
This is an identified failure path, not a recording of the user's device event.

## Decision

Use a dedicated native ShareActivity for the registered text/XHTML share actions.
Persist each delivery before opening/resuming MainActivity, then hand off through
an app-owned MethodChannel. Keep explicit old MainActivity share targets working.
Both receiving entry points handle new intents. Android can deliver a second
NEW_TASK share to the already-starting receiver via onNewIntent; the rapid-share
instrumentation regression reproduced that case while implementing this change.
The receiver uses singleTask so repeated launches deliver their new intents
instead of merely bringing forward the existing task, and redirects after resume.

Native SharedPreferences stores app-private `{id, text}` JSON entries, with a
synchronous commit before a successful receipt. A shared lock serializes entry
points and acknowledgements. Read again on Flutter startup/resume regardless of
notifications, drain serially, and acknowledge one native delivery only after
the durable Dart inbox accepts it. The Dart inbox acknowledges its URL only
after SQLite capture. Interrupted acknowledgement may replay a receipt; existing
URL reuse preserves the source and its annotations. Do not reset the Android
plugin's transient payload as part of this path; it is no longer the receiver.
iOS remains on its existing extension/plugin path.

## Consequences and limits

Package identity, SQLite paths/schema, originals, existing UUID/locator contracts,
Dart pending-share format and HTTP API remain unchanged. Raw pre-Flutter receipts
stay in device-local app storage and are not in workspace ZIPs. No backend,
telemetry, billing, inference or guaranteed background extraction is added.
No private Instapaper implementation or zero-access encryption is claimed.
ShareActivity shows a localized Retry/Cancel error if receipt cannot be committed.

Native tests cover queue reopening, independent/stale acknowledgement, actual
Activity-to-Flutter-to-SQLite delivery and rapid arrivals. Flutter tests cover
missed-notification recovery, write/ack failure, draining races, reader navigation,
preservation and forbidden backend transport. See testing.md for observed results.
Phone OEM/browser intents, signed release updates and website readability require
separate acceptance; do not equate local persistence with successful extraction.
