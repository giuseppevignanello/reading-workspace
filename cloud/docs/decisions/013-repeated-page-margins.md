# 013 — Reversible, global page-margin filtering

Date: 2026-10-16

Add independent local, workspace-wide preferences for hiding repeated headers and repeated footers. Both default off to preserve existing reading behavior and references. Expose the same controls in application Settings and in the reader. Apply them to both extracted reading modes, never to original PDF rendering or persisted source content.

Use repeated short lines at explicit page boundaries as evidence. Require at least three matching eligible pages and 60% coverage; allow independently evidenced alternating odd/even titles. Normalize numbering and whitespace for comparison only. Do not infer pages from ordinary article/EPUB paragraphs or TXT line breaks. Unique footnotes and unknown/unreliable extraction remain visible. False positives and missed margins are possible; switches restore text immediately without a destructive re-import.

Represent omissions as source UTF-16 ranges and compose the existing ReaderText mapping back to original code-point offsets after filtering/reflow. Preserve exact quotations, files, hashes, locators, existing annotations and complete migration snapshots. Invalidate page-layout display caches when preferences change. Persist only two SQLite metadata booleans; no API/schema/subscription changes, sync writes, telemetry, remote AI or new dependency. Preferences belong to the active local/account database and are not transferred as cloud content.

Domain and widget tests cover detection thresholds, independent/global behavior, exact provenance, local persistence/failure and no transport. Native device typography/gesture acceptance and diagnosis against arbitrary real-world PDFs remain separate checks.
