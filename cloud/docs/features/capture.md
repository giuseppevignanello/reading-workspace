# Capture and extraction

## Python and independent-project update — 2026-10-23

Current behavior: this feature's cloud paths run in Python and require owned authenticated/subscribed access. The mobile application is a separate standalone project with no backend, AI, billing or telemetry calls; earlier upgrade/sync descriptions below are historical future-integration contracts. No local originals, sources, annotations, stable UUIDs or pending recovery snapshots are removed by the project split.

Contracts/implementation: preserve `/api/v1` entity JSON, source hashes and Unicode code-point locators; web CSRF uses `/api/v1/auth/csrf`. Cloud implementation now lives in `backend/workspace/` with SQLAlchemy/Alembic and a Python worker. Original encrypted cloud files are explicitly transferred using a read-only source importer; new `rw_*` tables do not overwrite previous tables. The native purchase dependency and mobile network implementations were removed. Mobile owns its reader, SQLite, fixtures and documentation independently.

Validation: current Python domain/authorization/import tests, web regressions/build/lint and mobile SQLite/widget/analyzer results are recorded in [testing](../testing.md) and [status](../status.md). Earlier dated test counts and framework-specific implementation names below describe historical versions, not acceptance of the rewrite. Live providers, PostgreSQL production roles, native devices, large-library scaling and actual data cutover remain separate acceptance. See [decision 022](../decisions/022-python-and-independent-projects.md).


## User behavior

Save a URL into the library immediately, optionally with tags/collection. In free mobile mode, the device persists and parses the original page locally, with no FastAPI request. PDF/EPUB/TXT imports store/process original bytes offline; see [local-first](local-first.md). In subscribed cloud/web mode, the server records the item before enqueueing extraction; hostname DNS lookup occurs in the worker, so DNS outages do not prevent saving a syntactically valid link. Private literal IPs and ambiguous numeric host forms are rejected immediately. Failure preserves the link and annotations; retry and open-original remain available. Cloud PDF/EPUB/TXT imports retain encrypted originals. Migration preserves exact local extraction instead of running a second extractor.

## Contracts and implementation

Python `workspace/domain.py`, `extraction.py`, `worker.py` and encrypted `storage.py` implement cloud capture/upload/retry. Normalized URL identity is scoped to its owner. BeautifulSoup extracts safe text, pypdf parses PDFs and a bounded ZIP/spine reader handles EPUB. Pinned requirements replace the previous parser dependencies. Fetch limits: 2 MiB, four redirects, HTTP(S) ports 80/443, public IPs only, TLS verification, IP pinning, no inherited proxies/scripts. Capture and the durable job commit together before extraction. Workers verify current subscription and preserve original URLs/files on failure. See decision 022 for the standalone mobile boundary.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Durable queued capture, duplicate handling, private-address rejection, failed extraction preservation, retry, encrypted upload, source-content sanitization tests; local source/EPUB/export tests and subscription denial before extraction.

## Limitations and future changes

Paywalls/login/bot protection are not bypassed. Dynamic pages and scanned PDFs can fail or yield partial content. Native file imports do not require connectivity. Original PDFs and EPUB/TXT passages remain readable offline. Language, publication time, canonical URL, author, and publisher are best-effort metadata; featured images outside the extracted article body may be omitted.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.

## Immediate mobile capture and share visibility — 2026-10-19

Home's add button expands **Upload Document** and **Save Link**, reusing existing local PDF/EPUB/TXT import and URL capture. Selecting either action closes the menu; Back closes expanded actions first. The URL dialog prevents repeated submissions while saving and owns its text controllers until its route is disposed, including the exit animation.

Both mobile URL entry points now confirm durable URL storage before waiting for the website. The source appears on Home, with extraction status, while on-device download/parsing continues. Recently saved explicitly sorts `captured_at` descending rather than negative local IDs. Shared captures return to Home, rather than Documents (which lists drafts/source notebooks and omits unannotated sources). Opening a queued article awaits its existing extraction job and refreshes its readable passages. Queued/processing article records are retried at startup after an interruption. Failed downloads retain the source with retry/open-original controls; success acknowledgement means the link is saved, not that extraction succeeded.

Reproduced causes: shared captures navigated to a screen that hid the new source; negative timestamp IDs sorted older local captures before newer ones; both UI callbacks waited for extraction before refreshing; failed extraction rewrote the pre-organization record and lost tags/collections; valid mixed-case HTML Content-Type values were rejected; the URL dialog's controllers could be disposed before its exit animation completed. Controlled HTTP/SQLite and widget regressions verify these cases. No particular live website failure or missing native share registration is claimed: both native configurations already register share targets.

Implementation/contracts: `capture(extract: false)` persists and organizes before returning. `prepareArticle` coalesces concurrent work for a document; extraction updates reread the current record, preserving current organization/version and avoiding resurrection after deletion. Errors retain current metadata and successful retries clear the old error. Sync skips active article jobs, and explicit upgrade waits for them before freezing its migration snapshot. Existing URL/content bounds, source-only fetching and local-free authorization remain. Media-type matching is case-insensitive.

`ShareInbox` serializes pending native deliveries in existing secure storage under `pending_share_queue` as a JSON URL array. Startup migrates the old `pending_share` only after the new queue is persisted. It retains distinct URLs and acknowledges only the captured URL, after SQLite persistence; failed writes retain pending entries. Initial plugin payloads are reset only after safe receipt. Startup and stream callbacks share one saving loop. Share captions and iOS message fields use the same HTTP(S) URL extraction. Sharing an exact URL already in the workspace reuses that source, preserving annotations and avoiding duplicates after interrupted acknowledgement; ready content is not re-extracted automatically. Manual repeated URL saves retain their previous behavior. These changes add no backend endpoint/schema or native dependency.

Validation covers delayed download with immediate UI confirmation, cold/warm mocked native callbacks through SQLite to an opened reader, caption/query parsing, failed acknowledgement and queue reopen, shared URL reuse, redirects and HTML media types, extraction failure/retry, retained tags/collections, interrupted capture recovery and zero backend transport. Native OS delivery, signing and website-specific access restrictions still require real-device/live-source verification. Work is resumed when the app runs; this is not a new guaranteed background extraction service. HTTP-only sites remain subject to native transport policies, and paywalls/login/bot protection are not bypassed.

Verification for this update: all 105 mobile tests and Flutter analysis passed, including complete pasted/shared URL-to-reader fixtures, delayed downloads, startup recovery and extraction-before-migration checks. All 47 web tests, production build/lint and 46 backend workspace/subscription/migration tests passed. These are automated fixture results, not signed native share-sheet or particular live-website acceptance.

## Tolerant mobile HTML parsing — 2026-10-19

Pasted and shared articles use `reader_mode`'s HTML parser (`ParserType.html`) instead of its default JSDOM parser. The default parser was reproduced returning `No readable article content was found` for valid HTML with omitted paragraph/body closing tags and unquoted/boolean attributes. The existing HTML adapter accepts these forms and uppercase script closing tags while retaining Readability's article selection and active-content removal. Relative passage links are still resolved by `htmlPassages` against the final downloaded URL; title, author, language and Unicode content remain available.

No API/schema, dependency version, download limit or subscription/transport policy changes. Existing ready sources, passages, hashes, originals and annotations are not rewritten. Failed saved sources can use the existing Retry action; both capture entry points share the corrected extractor. Script-only pages still fail rather than saving script contents as article text. Paywalls, bot protection and pages that require JavaScript remain unsupported; no live-site or native-device acceptance is claimed.

Validation: parser regressions reproduce the original failure before the change and cover valid HTML variants, metadata, Unicode, relative/unsafe links, navigation/script exclusion and script-only failure. Pasted/shared URL-to-reader widget fixtures now use unquoted/boolean attributes and omitted paragraph endings; existing local-domain tests cover durable failure/retry, annotation/organization preservation, migration acknowledgement and no backend transport.

Verification: all 110 mobile tests and Flutter analysis passed; all 47 web tests, production build and lint passed. `git diff --check` passed. The web build retains its existing large-bundle advisory.

Follow-up live-source check: the user supplied `https://www.iltascabile.com/linguaggi/sociale-parasociale/`. Downloading its public HTML returned HTTP 200 (95,031 bytes). A temporary local Flutter comparison reproduced the old parser returning null and verified the updated `LocalContent.parseArticle` returning ready content with the expected title, 44 passages and 28,243 extracted characters, excluding the checked navigation label. The downloaded article and temporary probe are not committed. A synthetic regression additionally covers a quoted script URL followed by a trailing boolean `async` attribute, as present in this page. This verifies the retrieved HTML with the app's extractor; it does not establish native share delivery or device acceptance, and the live site may change.

## Home onboarding — 2026-10-20

Empty mobile Home exposes Save a link and Import file directly, in addition to the existing add menu; both invoke the established local handlers and disable while the workspace is busy. Web empty-state copy lists PDF, EPUB and text imports, and its shared Import control is keyboard focusable with visible focus feedback. No capture payload, extraction, subscription or storage behavior changed. Home widget checks cover both mobile onboarding callbacks in light/dark themes at narrow width with enlarged text; existing workspace regressions continue to exercise SQLite capture with backend transport forbidden. Native file-picker acceptance remains a device check. See [Home design](organization-search.md#home-and-workspace-design--2026-10-20).

## Mobile first-share navigation and saved media — 2026-10-21

After a native shared URL is durably captured, mobile dismisses any open reader/editor routes and shows Home, including the newly saved source. Previously a warm share could save successfully behind the existing reader, making the first delivery appear lost. The secure inbox still acknowledges only after persistence, reuses an existing exact URL, and leaves failed captures retryable. Cold-start, warm-start and sharing from an open reader are covered by widget/SQLite fixtures; actual OS share delivery remains a device acceptance check.

New local article captures preserve images found in the readable article body as additive passage `images` entries: `{src, alt, data?}`, where `data` is a raster data URI. Relative image addresses use the final article URL. PNG/JPEG/GIF/WebP downloads use the source HTTP client, at most 24 distinct URLs, 2 MiB per image, 8 MiB total received bytes, four redirects and a shared 15-second media deadline. Only HTTP(S) source URLs are followed; active content/SVG is never rendered. Optional media failure does not fail extracted text. Missing image bytes retain the source URL/description. Text extraction and its content hash remain independent of images.

EPUB imports resolve packaged raster images relative to each chapter in the retained original archive, without network requests, using the same per-image/count/aggregate bounds. External HTTP(S) links continue to use the existing passage `links: [{text,url}]` contract. Inline image bytes are trimmed if needed to keep the extracted representation below 3,500,000 JSON characters, leaving headroom in the existing 4,000,000-character migration record. Source URLs/descriptions and original imported files remain intact. SQLite/export/frozen migration snapshots retain these additive fields; no backend route, subscription, locator or database schema changes are introduced.

Limitations: media is best-effort within Readability's chosen body, excludes CSS backgrounds/SVG and may miss script-only, authenticated or unsupported lazy-image sources. Existing articles that already discarded their image data are not silently re-extracted; new captures/imports gain media, while existing extracted links are immediately usable. Original PDFs retain their figures in the PDF viewer; extracted PDF/TXT text does not acquire image or link metadata. EPUB internal chapter/fragment hyperlinks remain unsupported. Cached-reader opening never fetches image URLs, including failed images.

Validation: fixtures cover final-URL resolution, successful image persistence through SQLite/export/migration snapshot, failed/unsupported/oversized media, offline EPUB assets and external links, both reader modes, and sharing while a reader is open. These are automated checks, not signed Android/iOS or live website acceptance.

Verification for this update: the complete 174-test mobile suite passed and Flutter analysis was clean; the media suite and analysis were rerun after the final bounded-stream refinement. Existing audio work in the working tree was preserved. No backend/web behavior was changed or newly claimed as validated by these mobile fixtures.

## Sources without files — 2026-10-30

Subscribed web users can create an external bibliographic source with title, optional author and edition, then take notes in its notebook without uploading anything. No extraction, blob or synthetic passage is created. This is an additive `/api/v1/documents/external` contract; upload/link behavior is unchanged. See [external sources](external-sources.md) for data contracts, authorization, validation and limits.
