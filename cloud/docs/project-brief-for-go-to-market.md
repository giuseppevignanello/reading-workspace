# Reading Workspace — Technical and Product Brief for Go-to-Market Planning

**Prepared:** 19 October 2026  
**Audience:** An AI agent helping the founder define positioning, go-to-market, and marketing strategy.  
**Purpose:** Explain the product, its implementation, commercial boundaries, and launch constraints without confusing intended scope with released functionality.  
**Evidence basis:** Repository documentation and selected implementation files in the current working tree. This is a technical handoff, not market research, a security audit, or release certification.

## 1. How to use this brief

Read this document as a self-contained description of the product. Use its technical facts to develop and test commercial hypotheses. Do not treat suggested customer segments, differentiation, or conversion triggers as validated demand.

The repository contains ongoing, uncommitted implementation changes. This brief includes behavior described in the current feature documents and supported by the inspected source; it does not imply those changes are deployed or available in an app store. No automated suites were rerun while preparing this document. Test results mentioned below are historical evidence recorded in the repository.

Source precedence matters:

1. The approved local-free/cloud-subscription decision and the opening architecture update in `design-doc.md` define the current business and access model.
2. Current feature documents, including their dated updates, explain detailed behavior and limitations.
3. Current source files establish that an implementation exists; they do not establish production acceptance.
4. Older design sections and summary documents sometimes describe superseded behavior.

Examples of stale statements: earlier text describes billing, EPUB imports, and multi-source AI as future work, although newer feature docs and source implement them subject to acceptance gates. Earlier Inbox navigation and per-passage resume buttons have also been superseded. Do not build positioning around those older descriptions.

## 2. Product identity and purpose

**Working name:** Reading Workspace. A final commercial brand, domain, and trademark clearance are not established by this repository.

Reading Workspace is a personal workspace for saving digital sources, reading them, recording source-linked notes, organizing a library, finding information again, and optionally asking AI questions grounded in saved material.

The intended workflow is:

```text
Capture or import → Read → Highlight and annotate → Organize → Retrieve → Understand and write
```

Supported sources include web articles, PDFs, EPUBs, and UTF-8 text files, with extraction and format limitations described below. Users can preserve originals and keep the connection between their own writing and the material that informed it.

The product combines a reading library with source notebooks and writing documents. A source notebook groups notes attached to one original source. A writing document contains authored prose and can attach notes from multiple sources. One canonical note can appear in multiple writing documents; editing it updates its displayed content in each attachment. Independent duplication is available when the user wants a separate version.

Optional subscribed cloud capabilities add web access, synchronization, server-side processing, and source-grounded AI.

## 3. The commercial boundary: free local mobile, subscribed cloud and web

This boundary is central to both architecture and positioning. The model is broader than charging only for AI.

| Capability | Anonymous free mobile | Subscribed mobile/cloud | Subscribed web |
|---|---|---|---|
| Start without an account | Yes | Explicit sign-in needed for cloud | No |
| Local library and imported originals | Yes | Yes, including cached cloud originals | Server-backed library |
| Article capture and extraction | On device; fetches original website | Local operations plus cloud processing where applicable | Backend processing |
| PDF/EPUB/TXT import and extracted reading | Yes, within limits | Yes | Supported through backend extraction |
| Highlights, notes, source notebooks, writing documents | Local | Local with acknowledged reconciliation/sync | Cloud |
| Collections, tags, and search | Local | Local and cloud | Cloud |
| Local ZIP export with originals | Yes | Yes | Separate authenticated cloud JSON export and original downloads |
| Cross-device cloud synchronization | No | Yes, after verified access and full migration acknowledgement | Yes |
| AI questions and summaries | No | Requires entitlement, consent, and configured provider | Same |
| Backend telemetry in local mode | None | Limited content-free aggregate counters on cloud paths | Limited content-free aggregate counters |
| Offline operation | Previously available local content | Cached content; network needed for cloud/AI | No implemented offline service worker |

**Free mobile is intended to remain free forever.** It is a usable product without a subscription, account, backend deployment, or AI service. Device storage, operating-system behavior, and documented import limits still apply.

**Web requires authentication and a separate active cloud subscription entitlement.** Creating an account does not unlock the web library. Active paid, time-limited trial, and promotional entitlements share the same server-side access gate.

**No commercial price is fixed in the repository.** Pricing, billing cadence, trial availability, discounts, and packaging still require founder decisions and research. Stripe trials default to zero days; configurable trials are not evidence of a promised free month. Lifetime purchases are outside the current subscription model.

## 4. Customer problems and proposed audiences

The design document names students, researchers, professionals, and knowledge workers. These are intended audiences, not demonstrated customer cohorts or a proven initial market.

The product addresses several connected problems:

- Useful reading is scattered across bookmarks, tabs, messages, and files.
- Saving a link does not reliably turn into reading or reusable knowledge.
- Website layouts make sustained reading difficult.
- Notes lose their connection to the original passage.
- Users repeat work when moving material between reading and writing tools.
- Finding a remembered idea in a growing personal library is difficult.
- Moving between phone and desktop interrupts the workflow.
- AI answers may lack inspectable evidence from the user's sources.

Potential jobs to investigate include collecting material for a course, synthesizing reports, maintaining professional reading notes, and assembling source-backed personal writing. Academic use does not imply that this is a reference manager: citation-style formatting, bibliography management, DOI workflows, and institutional collaboration are not established capabilities.

A plausible value proposition to test is: **“Turn saved reading into reusable notes and writing, with the original source always within reach.”** A second angle to test is the free local mobile experience with an optional paid cross-device workspace. These are positioning hypotheses, not claims of market uniqueness.

## 5. Core user journeys

### 5.1 First use and free local activation

Mobile opens into an anonymous SQLite workspace. Home provides document import and Save Link. If an interrupted reader session exists, startup may reopen that source; a new incoming share takes priority.

A user can import a file, read available extracted text, save notes/highlights, organize sources, search, and export without registering. Fetching a new web article needs internet access to its publisher. Reading a previously imported or downloaded source does not require the service backend.

### 5.2 Capture an article

A pasted URL or native share becomes a durable local source before extraction finishes. The user sees confirmation that the link was saved, plus extraction status. Background-in-the-app parsing updates the item when content becomes available; work resumes when the app runs after interruption.

Failures keep the source, organization, and annotations. Retry and open-original actions remain available. Repeated exact shared URLs reuse the existing local source. Do not generalize this to perfect duplicate detection across every import method.

Subscribed web capture creates the source first and queues server extraction. Saving is distinct from successful extraction.

### 5.3 Read and annotate

Extracted passages support highlights and notes. Mobile offers vertical scrolling and optional page turning, text appearance controls, find-in-text, optional prose reflow, and reversible repeated-header/footer filtering for suitable page-based text.

Automatic device checkpoints restore approximate reading position. Device checkpoints are separate from synchronized reading-progress records; automatic resume should not be described as every viewport movement synchronizing across devices.

Notes retain the exact original quotation and source locator even when the display reflows text or hides margins. Mobile currently renders saved annotation ranges and note markers in both reader modes. Original PDF viewing has different capabilities from extracted-text reading.

### 5.4 Reuse notes in writing

Create a source-linked note, then attach it to an existing writing document or create a destination. The note remains in its source notebook. Attach it to additional writing documents as needed.

Attachments resolve a shared canonical note identity. Editing that note changes its current display in all attachments after normal refresh/sync. Duplicating an attachment produces an independent note for that destination. Historical user-note snapshots and source provenance remain recoverable if the canonical note is deleted.

The visual editor supports a portable formatting subset. Saving is explicit; unsaved editor buffers are not guaranteed to survive leaving the reader or terminating the app.

### 5.5 Upgrade safely

The user explicitly chooses cloud access, signs in, and activates or restores a subscription. The server verifies access before uploading content.

A resumable snapshot uploads records and originals while retaining the local workspace. Normal editing is paused during a pending migration. Full server acknowledgement followed by an atomic local mapping transaction enables synced mode. Interrupted, rejected, or conflicted uploads preserve the local material; a dedicated snapshot conflict-merge UI is not implemented.

### 5.6 Cancellation, expiry, and return to local

Canceling renewal preserves access through the verified period end. At expiry, mobile disables cloud transport and remains usable with local content. Web library access stops. Originals not yet downloaded before expiry may be unavailable locally; do not promise every cloud file is automatically on every device.

“Use local mode” stops this device's cloud activity immediately and does not itself cancel billing. Signing out preserves the account cache and opens a separate anonymous workspace.

Cloud recovery/export remains available to the authenticated owner without an active subscription. The approved retention policy is 90 days after effective expiry. Automatic destructive purge scheduling is disabled pending notices, backup lifecycle, and recovery readiness. Device data is outside that cloud purge policy.

## 6. System architecture

```mermaid
flowchart TD
    M[Flutter mobile] --> L[Local repository: SQLite, FTS, originals]
    M -->|Fetch saved article| P[Original publisher website]
    M -->|Explicit cloud mode and verified entitlement| A[Python FastAPI API]
    W[React / TypeScript web] -->|Authenticated session and entitlement| A
    A --> D[PostgreSQL with tenant RLS]
    A --> Q[Durable extraction queue]
    Q --> E[Tenant-scoped extraction workers]
    E --> P
    E --> D
    A --> F[Private encrypted original files]
    A -->|Consent and configured provider| AI[External AI provider]
    S[Stripe / RevenueCat] -->|Verified billing state| A
```

### 6.1 Backend

The backend uses FastAPI 13 on Python 3.12+, database-backed sessions authentication, PostgreSQL, durable jobs, and private file storage. Key components include:

- `WorkspaceController`: library, capture, files, annotations, organization, search, sync, export, and deletion.
- `AuthController`: registration, authentication, profile, consent, and tokens.
- `SubscriptionAccess` and premium middleware: authoritative access checks.
- `BillingController`: Stripe and RevenueCat integration.
- `WorkspaceMigration`: staged full-snapshot validation and atomic import.
- `ArticleExtractor`, `EpubExtractor`, `ExtractDocument`, and `SafeUrl`: bounded extraction and network controls.
- `GroundedAi`, `AiController`, and `AiMeter`: retrieval, answer/citation handling, and quota reservation.
- `SharedNotes`: canonical note identities and attachment behavior.

### 6.2 Web

The web client uses React 19, TypeScript, and Vite. Tiptap/ProseMirror provides visual note editing. Vitest and Testing Library cover behavior.

It is a responsive authenticated workspace. Unsubscribed accounts see subscription and account/recovery actions without loading or polling the private library. Browser session cookies are HTTP-only, with database-backed sessions CSRF handling.

Appearance and active-reader checkpoints persist in browser storage. Active reader restoration checks entitlement and authorized document access. Account changes clear private in-memory reader state and invalidate stale asynchronous responses.

There is no web offline service worker. Editor dependencies currently contribute to a documented bundle-size advisory.

### 6.3 Mobile

The mobile client uses Flutter/Dart for Android and iOS. Important dependencies include SQLite (`sqflite`), secure storage, `pdfrx`, `receive_sharing_intent`, Workmanager, local HTML/EPUB parsing libraries, Flutter Quill, and RevenueCat's Flutter SDK.

`WorkspaceRepository` coordinates local content, identities, migration, and cloud communication. `LocalStore` persists records, originals, FTS indexes, metadata, and durable reconciliation state. `LocalContent` extracts sources on device. `WorkspaceApi` defaults backend transport off and checks the transport gate before HTTP requests. Cloud communication requires HTTPS in release mode.

Anonymous and account-bound databases are separate. Stable UUIDs survive server integer-ID mapping. Tokens and share-inbox state use platform secure storage; the content database itself is not SQLCipher-encrypted.

Android sharing registration and an iOS ShareExtension target exist in source. OS delivery, provisioning, signing, background behavior, and device PDF performance still require native acceptance.

## 7. Data model and source provenance

| Entity or structure | Purpose |
|---|---|
| User | Cloud identity, profile, AI consent, provider customer relationships |
| Subscription | Provider, kind, state, verified start/end, cancellation, event ordering |
| Document/source | Type, title, URL, capture/extraction state, metadata, text/passages, content hash, optional original |
| Highlight | Selected source text, locator, content hash, optional note/color, removal/deletion state |
| Note | Body, optional source relationship, stable canonical note key, provenance, version, tombstone |
| Writing document | Note record with `metadata_json.kind = draft`, title, authored body, attached references |
| Collection/tag | User-owned organization with source relationships |
| Reading progress | Versioned synchronized progress/bookmark state |
| Device checkpoint | Local passage/fraction resume metadata, separate from cloud progress |
| Migration batch/record | Immutable manifests, exact payload/file hashes, staging and acknowledgement |
| Cloud identity | Mapping between workspace UUID identities and owned cloud records |
| Sync operation | Durable UUID operation identity for legacy idempotent replay |
| AI conversation/message | Fixed source set, answer, citations, model/time/token provenance |
| Usage counters | AI attempts and limited content-free operational counts |

### 7.1 Exact source locators

Annotation locators identify a passage plus `start` and exclusive `end` offsets. Stored offsets count Unicode code points; web/native editor selections commonly use UTF-16 units. Clients translate before saving. The selected quotation must match the original source substring.

Content hashes help identify stale locators. Article passage IDs commonly use `pN`; extracted PDF passages use `pageN`. Re-extraction can change passages and invalidate ranges, so stale annotations must be preserved without painting them over unrelated text.

Mobile display reflow and margin hiding transform presentation only. Mapping back to raw text preserves source quotations and offsets. Migration transfers original text/passages rather than running a new extractor.

### 7.2 Notes and portable formatting

`notes.body` stores a string in a supported Markdown subset, while editors display visual formatting. Supported formatting includes bold, italic, strike, inline code, headings 1–3, flat lists, and quotations. This is not full CommonMark, a page-layout engine, or a collaborative document format.

A canonical non-draft note has a stable UUID `note_key`. Draft `references[]` entries resolve that key and retain historical user-note/provenance snapshots. Current attachments avoid inserting source quotations into authored prose. Missing or ambiguous legacy references remain historical rather than being guessed or discarded.

Deletion uses durable tombstones for reconciliation. Deleting a note does not delete its source original, independent highlights, or historical attachment snapshots.

## 8. Capture and extraction internals

### 8.1 Local path

File import persists original bytes before extraction. TXT expects UTF-8; EPUB extraction follows the package spine; PDF extraction uses the bundled PDF engine. Article capture downloads from the original site and uses an HTML parser and reader extraction to produce structured safe text.

Scripts and unsafe links are excluded. Relative links resolve against the downloaded page. Failed parsing retains the saved record. Extraction is best effort, and metadata such as author/language may be missing.

### 8.2 Cloud path

FastAPI records capture before queueing `ExtractDocument`. BeautifulSoup text extraction extracts articles; pypdf handles PDF text; a bounded EPUB extractor handles archives. Originals are stored privately and encrypted using the configured storage encryption key.

The URL fetcher checks destinations and redirects, resolves public addresses, pins connection IPs, restricts protocols/ports, disables inherited proxies and script execution, and enforces time/size limits. Network egress restrictions and parser resource isolation are additional deployment requirements.

### 8.3 Extraction limitations

- Paywalls, authentication, bot protection, and access controls are not bypassed.
- JavaScript-dependent pages may fail or yield partial text.
- Scanned PDFs can retain a readable original but have no searchable extracted text; OCR is not implemented.
- DRM/encrypted EPUB is unsupported.
- Featured images and guaranteed complete publisher metadata are outside current behavior.
- A successful saved-link confirmation is not proof of successful extraction.
- Extracted PDF annotations are not geometric marks in the original PDF viewer.

## 9. Migration and synchronization contracts

### 9.1 Full snapshot reconciliation

A workspace and its records have stable UUIDs independent of local/server integer IDs. A persisted immutable snapshot contains exact record JSON, payload hashes, original-file hashes/sizes, and relationships expressed through UUIDs.

The client creates a batch, uploads missing records and originals, and requests completion. The server verifies the full manifest, ownership, versions, files, and relationships, then imports atomically. Only after receiving every authoritative mapping does the client atomically remap local records, relations, and file keys and enable sync.

Retries reuse the batch identity. Repeated completion returns the previous acknowledgement. Incomplete mappings, changed local data, changed files, expired access, and remote version conflicts stop activation. Local content and the pending snapshot remain recoverable.

Migration preserves sources, originals, annotation provenance, organization, progress, note identities, and deletion tombstones. An unchanged stale local record receives newer cloud state; a locally edited record with a conflicting cloud version is not allowed to silently overwrite it.

### 9.2 Normal sync and legacy outbox

New local edits use snapshot reconciliation. The legacy operation outbox remains supported with stable UUID operation IDs so retries are idempotent. Do not assume every operation exists in both protocols.

Pull synchronization uses bounded pages and a fixed watermark. The client advances its cursor only after applying all pages. Tombstones communicate deletions. Background scheduling is best effort under Android/iOS controls; there is no guaranteed sync interval or live collaborative editing.

A workspace binds to its first cloud account. Automatic merging of two non-empty local databases is not implemented. Snapshot migration has no dedicated automatic conflict-merge interface.

## 10. API and access boundaries

The API base path is `/api/v1`. Cloud IDs are positive integers; stable migration identities are UUIDs. Timestamps use ISO 8601 UTC. Client code must keep Unicode locator conventions aligned.

| Route group | Examples | Access |
|---|---|---|
| Authentication | `/auth/register`, `/auth/login` | Public with throttling |
| Account and recovery | `/me`, `/export`, `/export/files/{id}` | Authenticated owner; no active subscription required |
| Subscription and billing management | `/subscription`, `/billing/checkout`, `/billing/portal`, `/billing/mobile/refresh` | Authenticated; activation/management does not require existing access |
| Library and capture | `/documents`, `/captures`, document file/retry/archive/progress routes | Authenticated and subscribed |
| Annotation and organization | `/notes`, note entries/duplicate, `/highlights`, `/collections`, `/tags`, `/search` | Authenticated and subscribed |
| Migration and sync | `/migrations`, `/sync` | Authenticated and subscribed |
| AI | `/ai/ask`, `/ai/summarize`, conversation retrieval | Authenticated and subscribed; generation also requires consent/configuration/quota |
| Provider webhooks | Stripe, RevenueCat, optional signed normalized billing adapter | Provider-specific verification; not end-user entitlement grants |

Web uses database-backed sessions stateful sessions and CSRF protection. Mobile uses secure-storage bearer tokens, currently expiring after 30 days; expiry requires explicit sign-in again.

Important errors include `401` for unauthenticated access, `402 subscription_required` for inactive premium access, `403` for missing AI consent, `404` for missing/not-owned content, `409` for conflicts, `422` for invalid input, `429` for throttling/quota, `502` for invalid/unavailable AI responses, and `503` for missing provider configuration. Version conflicts expose current state for review, not automatic overwrite.

## 11. AI: implementation and practical limits

AI is an optional cloud capability. It is absent from free local mode. Generation requires an active entitlement, user consent, an approved/configured provider, readable owned sources, and remaining usage allowance.

Implemented source workflows include summaries and questions over one source or up to ten selected sources. A conversation's source set is fixed; changing source selection starts another conversation.

The retrieval baseline is conventional keyword scoring, not vector search. The service chooses up to 24 passages within 16,000 source characters. Summary selection follows passage order. It calls a configurable chat-completions-style provider endpoint with a structured JSON response contract, a 1,000 output-token limit, and a 45-second timeout.

The provider returns an answer, an insufficient-evidence flag, and citations with passage identifiers and quotations. The backend rejects quotations that are not exact substrings of the retrieved passages. Multi-source identifiers are mapped back to original document/passage/hash locators. Monthly attempt reservation is committed independently so failed attempts cannot evade the quota.

**Citation validation proves that quoted text exists in supplied context; it does not prove that every interpretation or inference is correct.** This is not a hallucination-free guarantee. Long sources may be only partially represented by bounded retrieval. Embeddings, semantic search, comprehensive long-document synthesis, and richer conversation-history UI are future work.

No real provider answers were verified in preparing this brief. Repository acceptance notes describe mocked responses and outstanding live-provider/policy work. Do not promise a particular model, provider, unlimited AI, or fully offline AI.

## 12. Billing implementation

Web purchases use Stripe hosted Checkout; management uses Stripe's customer portal. Native subscriptions use RevenueCat backed by Apple/Google store products.

The backend is authoritative. Checkout return pages and client SDK success do not grant access. Stripe events require signature verification and current subscription/customer/price checks. RevenueCat refresh and webhooks resolve the authenticated subscriber server-side. Client public SDK keys do not replace server secrets.

Entitlements include provider, state, type, start/end, cancellation-at-period-end, and event/version information. The server rechecks premium access on content requests; extraction jobs also check access. A local entitlement lease disables mobile cloud transport at expiry even offline, while server checks remain authoritative for remote access.

Source integrations exist, but live credentials, recurring products/prices, webhooks, portal settings, store offerings, sandbox testing, disclosures, and native provisioning remain acceptance requirements. Account deletion does not pretend to cancel a renewing external billing contract: verified renewal cancellation is required first.

## 13. Privacy, security, and ownership

### 13.1 Free local mode

Anonymous content lives on the device. Local operations do not call FastAPI, AI providers, or backend telemetry. Capturing a web page contacts that page's original website, which can observe a normal network request. Explicitly opening an original URL is also an external action.

SQLite relies on app-private storage and platform/device protection. It is not custom end-to-end encryption or SQLCipher. Removing the app or losing the device can lose data unless the user retained exports or has an applicable cloud copy.

### 13.2 Cloud mode

Cloud processing is server-side. Application services must read content for extraction, search, synchronization, and consented AI. Uploaded originals use private encrypted storage. PostgreSQL searchable fields remain readable to authorized application queries; volume/object/backup encryption and secure key operations are deployment responsibilities.

Tenant middleware establishes transaction-local PostgreSQL `app.user_id`. Forced row-level security protects content and relationship tables. Endpoint ownership checks remain necessary; RLS does not protect against a database superuser. Workers establish their own tenant context. Migration and runtime database roles are separated.

Imported HTML is converted to structured text rather than inserted as active page HTML. Note editors exclude active embeds and treat unsupported HTML/link/image syntax as literal content.

Operational metrics are limited content-free counters with monthly HMAC pseudonyms. They do not establish a full marketing analytics funnel. AI usage counters are private account data.

### 13.3 Export, deletion, and recovery

Local export produces a ZIP with `workspace.json` and original binaries under `files/<document-id>.bin`. Metadata identifies source formats; users can rename files for manual opening. There is no local ZIP restore UI.

Authenticated cloud export returns JSON and exposes separately authorized original downloads, including after entitlement expiry. Account deletion removes live relational content, sessions/tokens, and stored originals subject to verified billing cancellation. Backups expire under an operator-defined retention policy; instant selective deletion from all backups is not established.

Never describe the current architecture as zero-access, end-to-end encrypted, independently audited, or universally compliant. No formal enterprise certification, data-residency commitment, or compliance program is demonstrated here.

## 14. Capacity and implementation bounds

These are engineering bounds, not an approved pricing plan.

| Area | Current documented bound or limitation |
|---|---|
| Article download | 2 MiB; up to four redirects; backend fetch budget 25 seconds |
| Individual file import/migration original | 20 MiB |
| Local EPUB parsing | 2,000 entries; 100 MiB declared expanded size; 2 MiB per entry; 1,000 chapters |
| Snapshot migration | 20,000 records; 4 million characters per JSON record; 2 million extracted-text characters per document |
| Migration record upload | Client chunks 25 records; API accepts at most 50 per request |
| Library page | 50 source metadata records |
| Sync pull page | 10 documents / 50 records per other entity |
| Legacy sync push | Up to 50 operations |
| Cloud search | Up to 50 results per entity group; query length 1–200 characters |
| Note/draft body | 100,000 characters |
| Passage-note fallback quotation | Up to 20,000 Unicode code points |
| AI source selection | 1–10 sources |
| AI retrieval context | Up to 24 passages / 16,000 source characters |
| AI response request | 1,000 output tokens; 45-second provider timeout |
| Cloud recovery policy | 90 days after effective subscription expiry; purge scheduling not automatically enabled |

Large annotation lists and synchronous JSON exports need pagination/streaming or queued processing before very large-library claims. Snapshot migration is bounded rather than an unlimited streaming uploader. Local find-in-text scans loaded display text synchronously and retains matches in memory; very large sources may be costly.

## 15. Deployment, scaling, and cost drivers

The intended cloud deployment places the React build and Python FastAPI API behind HTTPS, ideally on the same origin for session/CSRF handling. Use a production web server/Uvicorn, PostgreSQL, private file storage, and separately supervised queue workers. Shared sessions/cache/queue infrastructure is needed for multiple API instances.

Scale API instances and extraction workers independently. Preserve tenant context and indexes. Protect worker egress, apply upload/parser memory and time limits, monitor queues, and test backup restoration with the required encryption keys. No measured uptime, RPO/RTO, capacity, latency, or unit economics are established by the repository.

Cost drivers include stored originals and backups, database/search load, upload/download bandwidth, extraction CPU/memory, AI requests/tokens, billing/platform fees, support, and operational work.

Free local activity does not consume the service's backend extraction/storage/AI resources through the designed local path. This does not make free users costless: distribution, engineering, support, testing, and acquisition still exist.

Pricing research should evaluate actual usage distributions and service costs before choosing storage or AI allowances. Do not infer unlimited usage from free local storage or invent a gross-margin estimate.

## 16. Implementation evidence and launch readiness

The repository includes domain, authorization, UI, and real-SQLite tests. It also contains a PostgreSQL verification script for restricted runtime credentials, RLS, and production FTS behavior. Provider tests mock external responses; SQLite backend tests alone do not verify PostgreSQL RLS.

The central status document records an older 14 October baseline of 54 backend, 22 mobile, and 6 web tests. Later feature documents record larger suites, including 124 mobile tests in the collection-dialog update, 47 web tests in recent reader/capture updates, and focused backend checks. These are dated records from different changes, not one freshly executed acceptance run. No suite was rerun for this documentation-only task.

Outstanding or conditional acceptance includes:

- Signed Android/iOS builds, native provisioning, physical/emulator device verification, and app-store availability.
- Real cold/warm share-sheet delivery, process termination, background scheduling, accessibility, IME/keyboard, and native PDF behavior.
- Live Stripe and RevenueCat purchase, restore, cancel, refund, expiry, and verified webhook delivery.
- Real AI provider behavior and approved retention/training terms.
- Production TLS, cookies/CORS/CSRF, runtime RLS role, storage/backup encryption, secret/key recovery, worker isolation, and restoration drills.
- Cross-device conflict and migration tests with real clients, including large libraries near the documented bounds.
- Customer-facing privacy/subscription disclosures, recovery notices, support processes, and safe retention operations.

The accurate maturity description is **“implemented product source with automated verification recorded for substantial workflows; production, provider, and native release acceptance remain conditional.”** There is no evidence here of a public launch, active subscribers, revenue, retention, or product-market fit.

## 17. Claims the marketing agent may and may not make

Even supported capability statements must be scoped to the platform and release actually offered to customers.

| Candidate statement | Required qualification |
|---|---|
| “Use the mobile reading workspace without creating an account.” | Supported local product direction and implementation; confirm release availability |
| “Read and annotate imported content offline.” | Content must be locally available; source/format limitations apply |
| “Free mobile reading, notes, organization, and export.” | Approved tier promise; do not turn cloud/web/AI into free benefits |
| “Keep notes connected to their original passages.” | Extracted-text provenance; not advanced original-PDF coordinates |
| “Reuse one note across multiple writing documents.” | Shared canonical notes with independent duplication; not real-time collaboration |
| “Optional cloud sync and web access.” | Active subscription, acknowledged migration, connectivity, and release acceptance |
| “Ask questions across selected sources with verifiable quotations.” | Provider configured, consent, quota, bounded retrieval; interpretation can still be wrong |
| “Your local library remains after cancellation.” | Preserved local/cached content; cloud recovery window is separate |

Unsupported or misleading claims include:

- Everything is free, including web and cloud.
- Unlimited storage, unlimited document size, unlimited AI, or unlimited migration.
- Fully offline AI, semantic/vector search, OCR, or scanned-document text search.
- Universal website extraction, paywall bypass, or all EPUBs including DRM.
- A released browser extension, desktop-native application, public sharing network, or team collaboration suite.
- Full reference-manager functionality, bibliography generation, DOCX export, or arbitrary rich document layouts.
- Perfect synchronization, automatic conflict merging, guaranteed background intervals, or guaranteed no-data-loss under every device failure.
- Zero-access/end-to-end encryption, certified security, or guaranteed AI accuracy.
- Approved app-store releases, validated conversion, market leadership, or measured customer outcomes.

## 18. Commercial implications to investigate

The following are reasoned implications of the architecture, not completed marketing research:

1. **Local activation can precede registration.** Acquisition and onboarding can focus on an actual reading-to-note outcome before introducing an account. Anonymous usage cannot be assumed visible in backend analytics.
2. **The paid upgrade needs an explicit job.** Moving between phone and desktop, maintaining a cloud copy, and using source-grounded AI are potential triggers. AI is one part of paid value; web access itself is subscribed.
3. **Trust can be demonstrated through behavior.** Preserved originals, portable local export, exact source references, and continued local use after cancellation are concrete demonstrations. Avoid stronger security guarantees.
4. **Capture and writing may offer a focused story.** Reusing source-linked notes in writing documents is more specific than “save all your knowledge.” Research whether that workflow solves a recurring problem for one audience.
5. **Launch channels depend on acceptance.** A mobile-first offer needs signed native releases and real sharing/import acceptance; a web-first offer starts behind a subscription gate. Choose a launch sequence based on evidence and distribution readiness.
6. **Measurement must respect the product promise.** Free local mode has no backend telemetry. Evaluate interviews, voluntary research, store metrics, and subscribed-side aggregate events; any new instrumentation needs explicit product/privacy review.
7. **Retention and support need design.** Explain cached-file limits, cancellation versus local mode, token expiry, migration conflicts, exports, and the absence of ZIP restore before they create support surprises.

## 19. Unknowns the strategy agent must resolve

The repository does not establish:

- The first target geography, language, or customer segment.
- A validated buying problem, willingness to pay, or frequency of use.
- Competitive superiority, competitor pricing, or switching barriers.
- A final brand, public launch date, store listings, or production domain.
- Subscription price/cadence, usage allowances, annual discounts, or final trial policy.
- Acquisition budget, team capacity, support capacity, or growth targets.
- User counts, activation/retention/conversion, revenue, CAC, LTV, or churn.
- A measured cost model, infrastructure scale, or provider agreement.
- Existing customer interviews, waitlist demand, institutional sales demand, or channel performance.

Ask the founder for this information. Research current competitors and pricing with dated sources before comparing. Do not fill these gaps with fabricated statistics or silently treat broad design personas as a chosen initial market.

## 20. Suggested assignment for the receiving AI agent

> Use this brief as product context. First separate implemented capability, release dependency, and market hypothesis. Help select an initial customer segment and a specific recurring job to solve. Develop positioning, messaging, packaging/pricing hypotheses, acquisition experiments, onboarding, and a phased launch plan consistent with free anonymous mobile and subscribed web/cloud/AI. Explain which recommendations need customer research or technical acceptance. Provide measurable experiments without adding backend telemetry to free local mode. Research current competitors and channel assumptions with dated evidence. Ask for missing founder constraints and do not invent traction, pricing, release approval, security guarantees, or customer outcomes.

Useful outputs include an evidence-ranked audience shortlist, positioning and message alternatives, a release-aware feature matrix, pricing experiments with cost assumptions, acquisition tests sized to the founder's budget, and an activation/retention research plan compatible with local privacy. A final strategy should distinguish what can be demonstrated today from what requires shipping or operational work.

## 21. Repository reference map

Paths below are relative to the repository root so this document remains portable.

| Question | Primary references |
|---|---|
| Product direction and superseding tier decision | `design-doc.md`; `docs/decisions/003-local-free-cloud-subscription.md` |
| Documentation entry and status | `docs/README.md`; `docs/status.md` |
| Free mobile behavior | `docs/features/local-first.md` |
| Subscription, providers, and retention | `docs/features/subscriptions.md` |
| Safe upgrade and reconciliation | `docs/features/local-cloud-migration.md` |
| Capture and supported formats | `docs/features/capture.md` |
| Readers, checkpoints, appearance, pagination | `docs/features/reading.md` |
| Notes, writing documents, shared identities, deletion | `docs/features/annotations.md`; decisions 004–007, 011, 015–016 |
| Search and organization | `docs/features/organization-search.md` |
| Offline behavior and synchronization | `docs/features/offline-sync.md`; `docs/decisions/002-synchronization.md` |
| Authentication and privacy | `docs/features/authentication.md`; `docs/features/privacy-data.md`; decision 001 |
| AI behavior and limits | `docs/features/ai.md`; `backend/app/Services/GroundedAi.py`; `backend/app/Http/Controllers/AiController.py` |
| API payloads and route gates | `docs/api.md`; `backend/routes/api.py` |
| Architecture and operations | `docs/architecture.md`; `docs/deployment.md`; `docs/setup.md` |
| Verification and release gates | `docs/testing.md`; `docs/release-checklist.md` |
| Mobile implementation | `mobile/lib/data/`; `mobile/lib/widgets/`; `mobile/lib/main.dart` |
| Web implementation | `cloud/web/src/App.tsx`; `api.ts`; `types.ts`; note/AI/subscription components |
| Backend model and migrations | `backend/app/Models/`; `backend/database/migrations/` |
| Dependency declarations | `backend/pip.json`; `cloud/web/package.json`; `mobile/pubspec.yaml` |

Reconcile stale summary text against the current feature contract before making a public claim. Revalidate this brief after changes to pricing, access gates, launch acceptance, migration behavior, AI providers, or privacy commitments.
