# 015 — Visible mobile selection annotations using existing source notes

Date: 2026-10-19

Reuse existing source-note identity and immutable source-reference ranges for notes on selected text. A note supplies its own visible range mark and does not require creating/linking a separate highlight record. This avoids partial two-record saves and preserves normal document-level note listing, sharing, editing, migration and highlight-independent provenance. No schema/API or authorization change is needed.

Project raw Unicode code-point bounds back into the current UTF-16 display using the existing monotonic reflow/omission maps. Paint the visible intersections only. Do not insert symbols into selectable text, change saved offsets, or rewrite originals. Hidden-only/invalid intervals remain stored without a visible mark. Notes and independent highlights can overlap; removing a highlight preserves note marks.

Place compact note controls in a reserved gutter, grouping nearby controls in a menu. Use identical text width for rendered pages, pagination measurement and search line navigation. Enable Add note in the selection menu and explicit marker taps in both reading modes. This refines decision 012's original FAB-only restriction: horizontal drawer swipes remain disabled in page mode, while explicit context-menu actions do not compete with page swipes. Native gesture/clipboard/accessibility acceptance still requires device testing.
