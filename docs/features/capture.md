# Capture and extraction

## User behavior

Save a URL into the library immediately, optionally with tags/collection. In free mobile mode, the device persists and parses the original page locally, with no Laravel request. PDF/EPUB/TXT imports store/process original bytes offline; see [local-first](local-first.md). In subscribed cloud/web mode, the server records the item before enqueueing extraction; hostname DNS lookup occurs in the worker, so DNS outages do not prevent saving a syntactically valid link. Private literal IPs and ambiguous numeric host forms are rejected immediately. Failure preserves the link and annotations; retry and open-original remain available. Cloud PDF/EPUB/TXT imports retain encrypted originals. Migration preserves exact local extraction instead of running a second extractor.

## Contracts and implementation

`WorkspaceController::capture/upload/retry`, `SafeUrl`, `ArticleExtractor`, `ExtractDocument`, bounded `EpubExtractor` and mobile `LocalContent`; normalized URL hash is user-scoped. FiveFilters Readability 3.3.3 is Composer-locked for PHP 8.3 (Apache-2.0); Smalot PDF parser 2.13.1 is LGPL-3.0. Revalidate licenses when upgrading/distributing. Fetch caps: 2 MiB, 25 seconds total, 4 redirects, HTTP(S), ports 80/443, public IPs only, TLS verification, IP pinning, no proxies/scripts.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Durable queued capture, duplicate handling, private-address rejection, failed extraction preservation, retry, encrypted upload, source-content sanitization tests; local source/EPUB/export tests and subscription denial before extraction.

## Limitations and future changes

Paywalls/login/bot protection are not bypassed. Dynamic pages and scanned PDFs can fail or yield partial content. Native file imports do not require connectivity. Original PDFs and EPUB/TXT passages remain readable offline. Language, publication time, canonical URL, author, and publisher are best-effort metadata; featured images are omitted.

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
