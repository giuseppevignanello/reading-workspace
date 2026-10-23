# 012 — Optional mobile pages over immutable extracted text

Date: 2026-10-16

Offer a local reading-mode preference alongside the existing vertical reader. Use Flutter's horizontal `PageView` with a subtle perspective/edge-shadow transition and accessible Previous/Next buttons. Respect reduced motion. Disable the Scaffold end-drawer opening drag in page mode and omit the context-menu note opener; the floating note button is the only opener in that mode.

Paginate display text, never stored passages. Measure using the rendered font, width and system scaling, retaining passage identity and UTF-16 slice boundaries. Fill a page with multiple passage fragments; split long passages at measured line boundaries. Reuse `ReaderText` mapping and shared selection actions for exact source provenance. Without selection, the note button anchors the visible fragment. Preserve original files and existing annotations with no API or migration changes.

Materialize pages incrementally with a one-page lookahead and lazily mount widgets. Passage jumps and restoration can measure preceding pages; unusually large single passages still incur full text layout. Repaginate around the first visible fragment after typography/viewport changes. The preference stays in active database metadata. Reuse the existing device checkpoint passage/fraction pair, interpreting the fraction as display position in page mode and vertical position in scroll mode; cross-mode restoration is approximate and does not overwrite synchronized progress.

The original PDF viewer, source details and full reader footer remain in vertical mode. This is a page-slide simulation, not a curl renderer, and selections do not cross page boundaries. No new native dependency or network service is introduced. Widget tests verify text coverage, resize, gestures, local persistence and exact annotation offsets; native-device animation/accessibility acceptance remains outstanding.
