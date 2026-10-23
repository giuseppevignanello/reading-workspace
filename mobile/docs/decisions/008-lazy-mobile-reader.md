# 008 — Lazy indexed mobile reading

Date: 2026-10-16

The mobile reader previously used a SingleChildScrollView with all passages in one Column. That made every SelectableText participate in initial layout, scanned every passage render box on each scroll tick, and rebuilt the reader when its active passage changed. This work grew with document length.

Use the locked scrollable_positioned_list 0.3.8 dependency to build a viewport window while supporting direct index jumps to unbuilt variable-height passages. A plain ListView.builder would remove eager layout but would not on its own preserve distant note/bookmark navigation. Keep the header and trailing source notes/actions as separate items and map each existing passage ID to its index plus one. Do not estimate paragraph heights or change extraction/annotation locators to make navigation work.

Listen to visible item positions and publish the active passage through a ValueNotifier consumed only by the slider and note FAB. Cache passage/checkpoint lookups outside scrolling callbacks. Use immediate jumps for checkpoints and slider navigation to avoid long animated traversals.

This is a rendering decision, with no backend, schema, migration, entitlement or authorization changes. Anonymous local reading still uses no network. Original files, text and Unicode offsets remain authoritative. Keep explicit saved progress separate from the current visible passage. Text selection remains scoped to a passage as before; distant offscreen widgets may be disposed.

Long-document widget tests validate bounded construction, distant navigation and restoration; existing local/domain tests guard source and annotation behavior. Device profiling remains necessary. A huge single passage and the grouped trailing notes can still be expensive; handle these only with locator-preserving changes and supporting evidence. Native original PDF layout remains the responsibility of pdfrx.
