# 053 — Supertonic ethical-use confirmation

## Choice

Require an explicit, localized confirmation before downloading the optional
Supertonic 3 model. The confirmation describes responsible synthetic-voice use,
prohibits non-consensual impersonation, deception, harassment and harmful
content, and links the user conceptually to the retained license and notices.

The confirmation is shown only for Supertonic and is not persisted as a blanket
permission. A later reinstall therefore asks again; cancelling or dismissing
the dialog starts no network request.

## Rationale and limits

This keeps the existing foreground-only, user-initiated download architecture
and avoids adding account, backend, telemetry or document-data state. It is a
clear product disclosure, not a substitute for the complete Open RAIL-M license
or legal review of a commercial release. The archive continues to retain its
upstream license and notices.

The copy is localized for English, Italian, Catalan and Spanish. Automated
widget coverage verifies the dialog blocks the Supertonic request until the
checkbox is accepted; native device rendering and store-policy acceptance
remain separate checks.
