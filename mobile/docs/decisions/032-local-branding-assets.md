# 032 — Project-local native branding assets

Date: 2026-10-30

Keep the supplied original and selected RGB master inside the mobile project. Generate Android legacy/adaptive and iOS catalog resources with an optional Pillow maintenance script, rather than adding a runtime package or cross-project build dependency. Keep the current launcher resource name, catalog, package/bundle/app-group identities and signing unchanged. Cloud owns an independent copy for its favicon. Future branding updates must update each project explicitly. See [behavior and validation](../features/app-icon.md).

Branding update, 2026-10-30: replace the selected master with the supplied cream/navy/coral square without cropping. Retain the previous master and both supplied originals. Match the Android adaptive background to the new cream corner; regenerate native resources using the existing independent script.
