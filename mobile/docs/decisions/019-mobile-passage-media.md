# 019 — Preserve mobile passage media without changing source text

Date: 2026-10-21

Store optional raster image source/description/data with existing passage objects, leaving their text, IDs and hashes unchanged. Use existing passage links for external navigation. Local capture downloads bounded source media; EPUB imports obtain assets from the retained archive. Images are optional and must never turn a readable article into a failed source. The reader uses saved bytes, avoiding automatic remote image requests when reading offline or reopening saved content.

Display media following the associated passage in scrolling mode and in a separate current-passage sheet in page mode. Text pagination, annotations and code-point locators continue to operate on original passage text. This avoids treating images as fabricated source text or moving existing annotation anchors. Do not silently re-extract saved sources to recover previously discarded media.

Additive passage fields travel inside the existing SQLite JSON, exports and complete migration snapshot. Bound embedded data to leave room within the existing migration row limit; excess image bytes are omitted during initial extraction while URLs/descriptions and imported originals remain available. No new endpoint or entitlement is introduced. Local access stays anonymous; cloud synchronization still requires the complete acknowledged subscription-gated migration.

Raster types and source extraction are best-effort. Original PDF figures remain in the PDF viewer; EPUB internal chapter links, SVG/CSS images and full original HTML layout remain limitations. Fixture tests establish local persistence and snapshot preservation, not signed native or cloud deployment acceptance.
