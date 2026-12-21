# Capture and extraction

## iOS photo library purpose — 2026-11-23

App Store Connect flagged Quolivra `1.0.0` build `3` with `ITMS-90683`. Runner
now declares `NSPhotoLibraryUsageDescription` in its main `Info.plist`, with
English, Italian, Catalan and Spanish overrides in the existing
`InfoPlist.strings` resources. The text explains that a photo chosen for a
reading source's featured image is stored on the device. The next build is `4`.

The iOS file-picker dependency includes a PhotosUI picker. **Set featured
image** still uses the Files picker with an image extension filter. The plist
entry introduces no new permission request or entitlement. Selected artwork
keeps the existing local `featured_image` storage contract. This change requires
no migration or API changes.

Local validation passed for plist syntax, all four translations, and Runner's
resource and plist configuration. The 32 targeted Flutter tests passed across
`inline_links_and_covers_test.dart`, `capture_flow_test.dart`,
`repository_test.dart` and `local_first_test.dart`. Before uploading the signed IPA, inspect
`Payload/Runner.app/Info.plist` for the purpose string and `CFBundleVersion`
`4`, and confirm the embedded share extension has the same build number.
Signed archive contents, native device behavior and App Store Connect processing
require release verification. Apple's separate `ITMS-90725` warning concerns
the iOS 27 SDK requirement starting April 2027.

## iOS share extension store metadata — 2026-11-22

App Store Connect rejected the build 2 IPA with error `90360`: the embedded
`ShareExtension.appex` lacked `CFBundleName`. Its plist now declares the name
as `$(PRODUCT_NAME)` (the existing target name, `ShareExtension`). The visible
share-sheet name remains `Quolivra` through `CFBundleDisplayName`.

Debug, Profile and Release extension configurations now load Flutter's
`Generated.xcconfig`. The extension plist and Xcode version settings use
`FLUTTER_BUILD_NAME`/`FLUTTER_BUILD_NUMBER`, matching Runner and honoring Flutter
build arguments instead of retaining a fixed `1.0.0`/`1`. That delivery used
`1.0.0+3`, since Google Play already accepted build 2. Bundle identifiers,
app group, share receipt behavior, local data and API contracts are unchanged.

Validation: plist/project syntax and all three extension configuration mappings
are checked locally. Full Xcode is unavailable on this machine, so resolved
archive metadata, signing, native sharing and App Store acceptance still require
a Codemagic archive/upload. The log's separate SDK warning is not error `90360`.

## Open with local documents and larger imports — 2026-11-18

Android registers `ACTION_VIEW` for local `content:`/`file:` PDF, EPUB, MOBI
and plain-text MIME types. iOS declares the corresponding document UTIs and
handles both cold scene connection and warm file-URL delivery. Selecting
Quolivra imports a private copy and opens its reader; it never edits the provider's
original. Existing link sharing continues to use its previous flow. Android is
not registered as a general web browser. Providers must supply a supported MIME
or UTI; mislabelled generic binary files may still need the in-app file picker.
This adds document opening, not arbitrary attachment sharing or new text formats.

Native receipt copies run on serial workers with bounded 64 KiB streaming before the temporary URI grant
expires (security-scoped coordinated reads on iOS). The existing private native
channel now also returns `{id: UUID, path: String, filename: String}` receipts.
Dart defers these until the local workspace is ready and acknowledges only after
SQLite stores the original/source. Native acknowledgement removes the staging
copy. The additive source field `local_open_delivery_id` prevents a replay after
failed acknowledgement from duplicating the source, UUID or annotations. New OS
open requests have new receipt IDs and intentionally create separate imports.
Interrupted extraction can retain a queued/failed source and original for retry.
Unacknowledged staging copies remain device-local, outside workspace ZIPs.

The previous 20 MiB cap was an application policy, not an OS restriction. The
new original-file cap is **100 MiB (104,857,600 bytes)**, shared by repository and
extractor and checked before file-picker reads and during native receipt copying.
PDF/EPUB/MOBI/TXT use the same threshold. The native copies use bounded memory;
SQLite import and parsing still materialize bytes and extracted text, so this is
not a guarantee that every 100 MiB book will fit a low-memory device. Existing
EPUB expanded archive/entry, MOBI expanded-text and image limits remain in force;
the workspace ZIP limit stays 256 MiB. No OCR or DRM support is added.

Opening or sharing an original saved in SQLite uses 512 KiB reads within one
transaction. This also handles previously imported originals larger than the
Android cursor window. The full original is still assembled in memory for the
reader or share destination.

No SQL schema, HTTP API, account, network permission, backend or telemetry change
is introduced. Existing records, originals, UUIDs and code-point locators are not
rewritten. See [decision 058](../decisions/058-open-local-documents.md) and
[validation](../testing.md#open-with-local-documents--2026-11-18).


## Durable Android share receipt — 2026-11-14

The Android Sharesheet now targets a dedicated `ShareActivity`. It normalizes
the supported textual payload and commits a local receipt before opening or
resuming the main application. Flutter reads these receipts at startup, on
notification and on resume; receipt does not depend on a live event listener.
After the existing durable Dart inbox accepts a link, the native receipt is
acknowledged by its delivery ID. SQLite source capture still precedes removal
from the Dart inbox. Retries reuse an existing source and preserve annotations.
The internal `com.quolivra.app/share_inbox` MethodChannel exposes `pending`
(receipt maps), `acknowledge` (`{id}`), and native-to-Dart `changed` notifications;
notifications carry no source content and are never the sole receipt record.
Incoming links take priority over reader restoration; saving returns to Home
and confirms that the link is saved before waiting for website extraction.

This replaces Android's plugin-only delivery path. The installed plugin retains
warm events only in memory: an event received before stream subscription is not
returned by `getInitialMedia`. The preceding format corrections did not address
that timing gap. iOS continues to use its existing extension/plugin path. Explicit
old MainActivity share targets are retained as a compatibility entry point.

Native storage is app-private SharedPreferences containing JSON receipts
`{id: UUID, text: String}`. Delivery is at least once, acknowledgements remove
only the selected ID, and duplicate URL capture uses existing reuse rules. No
native receipt is deleted before durable Dart acceptance. A native write error
shows Retry/Cancel rather than reporting success. Unsupported shares reach the
existing visible error path. The pre-Flutter Retry dialog follows Android's
language (EN/IT/CA/ES), before the Flutter app-language override is available.
The native pre-Flutter queue is device-local and
is not added to workspace ZIPs; handed-off links keep the existing backup format.
There is no new database schema, HTTP API, network permission or background
transport. Installed identity, existing storage, originals, stable UUIDs and
code-point locators are unchanged.

The public [Instapaper Android guide](https://instapaper.zendesk.com/hc/en-us/articles/30080720739853-Instapaper-for-Android-Getting-started)
is the interaction reference (Share → choose the app), not evidence of its
private implementation. See [decision 048](../decisions/048-durable-android-share-receipt.md)
and [validation](../testing.md#durable-android-share-receipt--2026-11-14).
The user's exact phone/browser payload and signed-device acceptance remain
unverified; native receipt and extraction success are separate outcomes.

## Android share format coverage — 2026-11-14

Android now offers the app for `ACTION_SEND` and `ACTION_SEND_MULTIPLE` with
`text/*` or `application/xhtml+xml`. The receiver recovers HTTP(S) links from
plain/formatted `EXTRA_TEXT`, HTML text/anchor destinations in `EXTRA_HTML_TEXT`
or ClipData, ClipData URIs, and an intent's data URI. HTML entities are decoded
before URL selection so `&amp;` does not corrupt a query. HTML parsing does not
execute scripts, fetch images or open content providers. A recognized text-based
multiple-share is normalized to a single-link delivery; attachment-only intents
remain unchanged and files still use the file picker.

The Dart inbox skips malformed/credential-bearing URLs before selecting a valid
article URL later in the same caption. Existing URL authorization, durable inbox
storage, SQLite persistence-before-acknowledgement, reuse of an existing shared
source, originals, annotations, UUIDs and Unicode code-point locators remain
unchanged. No schema, HTTP API or transport permission changes are introduced.
Only a selected source website may be contacted for article extraction.

The previous implementation was reproduced rejecting HTML share resolution and
losing HTML anchor destinations in real Android framework tests. A Dart regression
also reproduced rejection of an otherwise valid article after an invalid URL.
These demonstrate concrete receiver defects; the user's exact browser payload
has not been captured. See [decision 047](../decisions/047-android-share-format-coverage.md)
and [testing](../testing.md#android-share-format-coverage--2026-11-14) for emulator
coverage, commands and phone/browser acceptance limits. Older verification notes
below describe their dated implementation.

## iOS share extension API safety — 2026-11-11

The embedded `ShareExtension` target is compiled with Apple's extension-safe
API requirement and an explicit `PRODUCT_NAME` in Debug, Profile and Release.
It alone links the
`receive-sharing-intent` Swift package used to receive text and web-URL shares;
the main Runner target and generated Flutter plugin package keep their normal
application settings. The project has no CocoaPods `Podfile` or Pods workspace,
so no post-install override is required or used. See [decision 046](../decisions/046-ios-share-extension-api-safety.md).

The share extension remains limited to app-group handoff of supported shares;
source persistence, URL validation, local SQLite storage, stable UUIDs and
annotations are unchanged. Xcode/Codemagic device builds and a signed
share-sheet test remain required to validate the package's extension-safe API
use and OS delivery.

## Android browser share reception — 2026-11-02

Chrome/browser single-link shares are normalized before native plugin delivery,
both at cold startup and when the app is running. The Android adapter accepts
formatted `EXTRA_TEXT` and ClipData text/HTTP(S) URIs. When a link accompanies a
preview attachment, the article text takes precedence over the attachment.
It does not read content providers or change non-link intents. The existing
durable URL inbox and SQLite save/acknowledgement/reuse contracts remain intact.

A received nonempty payload without a recognizable link now reports that no
web link was found. Local resume/sync and an empty saving loop no longer erase
this message. Empty startup payloads remain normal. Sources, originals,
annotations, UUIDs, code-point locators, schema and API are unchanged; only the
selected source website may be contacted during extraction.

Java selection regressions, Flutter share/capture/preservation tests, static
analysis and debug APK compilation are recorded in [testing](../testing.md).
The reported Chrome failure has not been reproduced on the user's phone; no
device/emulator was connected and its exact Android intent was unavailable.
Native phone acceptance remains necessary. See [decision 041](../decisions/041-android-browser-share-links.md).

## Standalone mobile update — 2026-10-23

Current user behavior: this feature runs entirely in the mobile project without a backend, account, subscription, AI, billing or telemetry request. Article capture contacts only the original site. Cloud/account/upgrade descriptions in older sections below are historical future-integration contracts, not available actions.

Implementation/contracts: Flutter and SQLite retain the same original files, source representations, annotations, Markdown bodies, code-point locators, stable UUIDs, tombstones and local preferences. Old active/account databases reopen locally. `WorkspaceApi` has no request construction and always rejects transport; sync and old background deliveries are no-ops. The local immutable snapshot format remains available for recovery, while uploading/applying cloud acknowledgements is deferred. There is no dependency on a cloud checkout or parent fixture directory.

Validation: 178 local SQLite/widget tests and clean Flutter analysis cover the standalone app, including blocked transport with old active entitlements and preservation of existing notes/snapshots. Earlier dated platform/cloud verification below describes historical versions. Native signed builds, OS speech/share/network behavior and future API integration require separate acceptance. See [standalone architecture](../standalone.md).


## User behavior

Save a URL into the library immediately, optionally with tags/collection. In free mobile mode, the device persists and parses the original page locally, with no FastAPI request. PDF/EPUB/TXT imports store/process original bytes offline; see [local-first](local-first.md). In subscribed cloud/web mode, the server records the item before enqueueing extraction; hostname DNS lookup occurs in the worker, so DNS outages do not prevent saving a syntactically valid link. Private literal IPs and ambiguous numeric host forms are rejected immediately. Failure preserves the link and annotations; retry and open-original remain available. Cloud PDF/EPUB/TXT imports retain encrypted originals. Migration preserves exact local extraction instead of running a second extractor.

## Contracts and implementation

`WorkspaceController::capture/upload/retry`, `SafeUrl`, `ArticleExtractor`, `ExtractDocument`, bounded `EpubExtractor` and mobile `LocalContent`; normalized URL hash is user-scoped. FiveFilters Readability 3.3.3 is pip-locked for Python 3.12 (Apache-2.0); Smalot PDF parser 2.13.1 is LGPL-3.0. Revalidate licenses when upgrading/distributing. Fetch caps: 2 MiB, 25 seconds total, 4 redirects, HTTP(S), ports 80/443, public IPs only, TLS verification, IP pinning, no proxies/scripts.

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

## Text formatting on new imports — 2026-10-28

New TXT imports preserve leading/trailing whitespace, indentation and exact LF/CRLF/CR paragraph separators. Passage text concatenates to the decoded UTF-8 original; `extracted_text` stores that exact string, while `content_hash` retains its existing passage-based algorithm. TXT items remain paragraph-sized for lazy reading. HTML/EPUB extraction preserves explicit `br` breaks, nonbreaking spaces and `pre` whitespace; ordinary HTML whitespace is collapsed as in normal HTML flow. Source files, network limits and local-only operation are unchanged. Existing extracted records and their locators are never rewritten. Tests cover SQLite import/original download, exact source-note references and both reader modes; original CSS/PDF geometry and whitespace lost in old extraction are not reconstructed. See [reader formatting](reading.md#preserve-original-text-formatting--2026-10-28).

## Bibliographic capture without a file — 2026-10-30

Home onboarding and the + menu now offer Source without a file: save a title with optional author and bibliographic details, then open its local notebook immediately. No extraction, network request, fake original or passage is created. Existing URL/file capture remains unchanged. See [external sources](external-sources.md) for contracts, validation and limitations.

## Inline links, featured artwork and article introductions — 2026-10-30

Newly parsed article/EPUB links retain `{text,url,start,end}`, with exclusive Unicode code-point bounds in the passage’s exact extracted text. Hyperlinked words open their HTTP(S) target directly in scrolling, page-turning and guided text readers. Reference buttons after paragraphs are removed. Existing label-only records resolve at display time without a database rewrite; repeated old labels can remain ambiguous. Highlights, note anchors, selection, search and pagination still address the same stored text through `ReaderText`.

Article featured artwork prefers `og:image`, then `twitter:image`, then a readable-body image. It is cached locally alongside body media, using the existing 24-URL/2-MiB-per-image/8-MiB-total/15-second bounds and raster-only validation. Open Graph media outside Readability’s body is now included. Common `data-src`, `data-original` and `data-lazy-src` images are accepted. Optional media failures leave extracted text available; cached reader/library views never fetch image URLs. The existing 3,500,000-character extraction budget now includes artwork.

New EPUB imports recognize EPUB 2 cover metadata and EPUB 3 `cover-image` manifest items, even outside the reading spine. They read packaged raster bytes without network access. Other books/files can receive a local image manually; no PDF cover recognition, OCR, online lookup or SVG cover decoding is added.

All sources support **Set featured image** from Library’s source menu; Reader settings and the source-without-file notebook expose the same action. PNG/JPEG/GIF/WebP files up to 2 MiB are decoded before saving. Oversized source records fail with a smaller-image prompt, leaving existing data untouched. Thumbnails appear in source lists and Continue reading; scrolling readers and external notebooks show larger artwork. Manual artwork survives later extraction and backups. Top-level `featured_image: {src?,alt,data?,origin?}` is additive local JSON; no SQLite schema, backend transport or cloud authorization change is made.

Readability is supplemented with supported article/main subtitle, standfirst, excerpt and author-biography blocks from the original HTML. Missing blocks become deduplicated leading passages. This fixes the biography in the supplied Tascabile HTML; discovery remains best-effort for other layouts. Existing ready articles are not silently re-extracted: their source text, IDs, hashes and annotation locators are preserved. New captures/imports gain the new extraction behavior.

Validation: `inline_links_and_covers_test.dart`, `article_html_test.dart` and `passage_media_test.dart` cover extraction/rendering, safe inline anchors, metadata artwork, EPUB cover declarations and local-data preservation. A temporary extractor probe against the downloaded Tascabile HTML recovered 41 passages, including its author biography and subtitle, and the featured JPEG URL. This verifies that HTML extraction only, not native share delivery, image download on a phone or device acceptance. See [decision 034](../decisions/034-inline-links-and-source-artwork.md).

## Local ebook formats — 2026-10-30

Import file accepts PDF, EPUB, MOBI and UTF-8 TXT, case-insensitively. EPUB retains its existing spine-ordered chapters, title, offline packaged raster images and declared cover. New MOBI files use the same extracted reader, search, notes, code-point highlights, local speech and reading modes. The file picker and bundled EN/IT/CA/ES copy advertise both ebook formats.

`WorkspaceRepository.importLocal` saves original bytes before parsing, including malformed, encrypted or unsupported MOBI files. `LocalContent.document` emits `type: mobi` with existing passage IDs (`p0`, …), content/file hashes and HTTP(S) link ranges in Unicode code points. `MobiBook` validates the Palm database record table and MOBI header, concatenates text records before decoding UTF-8 or Windows-1252, and handles uncompressed/PalmDOC records and trailing metadata/overlap. The original file bound was 20 MiB (raised to 100 MiB on 2026-11-18); MOBI allows at most 10,000 records, 64 KiB expanded per text record and 2 MiB expanded text total. No new dependency, database migration, network request or cloud API is added. Existing sources/locators are not rewritten. UUIDs, notes, original downloads and ZIP backup use the existing contracts; cloud support for `mobi` is deferred with mobile sync.

Limitations: DRM, KF8-only, HUFF/CDIC and other encodings are rejected explicitly. Dual MOBI/KF8 books use only the legacy rendition. MOBI images, automatic covers, internal file-position links, original typography and advanced dictionary/fixed-layout content are not reproduced. EPUB internal chapter navigation and encrypted archives retain their existing limitations. Unsupported files remain saved and exportable; conversion to a supported DRM-free EPUB must happen outside the app. Native Android/iOS picker behavior remains a device acceptance check.

Validation: synthetic EPUB/MOBI fixtures exercise extraction, Unicode link offsets, spine order, PalmDOC operations, Windows-1252 punctuation, trailing records, malformed bounds, unsupported variants, SQLite originals, notes/highlights, stable UUIDs, retry and ZIP export with both source and backend HTTP clients forbidden.
