# No-AI transition: Phase 0 repository audit and implementation plan

Date: 2026-10-20. Status: **proposed; awaiting founder approval; Phase 0 only**.

Source brief: [reading_workspace_no_ai_transition_codex.md](../../reading_workspace_no_ai_transition_codex.md). Inspected checkout: `025565d` (`delete note & fix article sharing problem`). At audit start, the brief was the only untracked file; there were no tracked modifications. This audit adds only this document. It does not change application code, migrations, dependencies, runtime configuration, provider products, user records, or subscription contracts.

## 1. Findings and scope boundaries

The repository already implements anonymous local mobile use and one time-bounded cloud entitlement. The transition is primarily AI retirement, portable export, commercial configuration and optional storage accounting. It is **not** a migration from existing AI/Sync subscription tiers: no such tier hierarchy, credit balance, top-up product or consumable purchase path was found in the inspected source.

| Area | Existing implementation | Required work / deviation from brief |
| --- | --- | --- |
| Local free mobile | Flutter/SQLite, originals, on-device extraction, annotations, drafts, organization, search, ZIP export; backend transport defaults off | Preserve this path. Add Markdown/TXT notes export without login, entitlement refresh, provider calls or telemetry |
| Cloud/web access | One `entitlement.active` gate, `premium` middleware, paid/trial/promotional provenance | Expose Workspace Pro consistently; preserve wire compatibility and verified paid-through access; do not rewrite `kind` as a plan name |
| AI | Single/multi-source synchronous Q&A and summaries, consent, quota reservations and history API | Stable server retirement response before side effects; remove both clients' AI entry points; preserve histories pending policy |
| Billing | One configured Stripe price; RevenueCat current Offering and configured `premium` entitlement | Monthly/annual selection and accepted-price compatibility need work. Actual provider IDs, prices, public launch and paying customers are unknown |
| Portable export | Local full-workspace ZIP; authenticated cloud JSON and separate original downloads | No source/collection/draft Markdown/TXT serializer, export preview/options, or outgoing native file-sharing implementation found |
| Storage | Per-file import limits and migration manifest file sizes/hashes | No durable per-account byte meter, storage quota, reservations, capacity preflight or usage UI found; 5 GiB is a proposal |
| Notes and navigation | Canonical note UUIDs, shared attachments, independent duplicates, historical snapshots, reference buttons and passage navigation | Reuse semantics; add export projection and stale-position validation; avoid redesigning existing editors |
| Localization | Client strings principally English; user `locale` field; Italian operational documentation | No application EN/ES/IT message catalogs or locale-switching implementation found; locale field is not localized UI support |

Source implementation and mocked tests do not establish deployment or store acceptance. Do not infer that there are no customers from empty example configuration or old documentation saying billing is disabled. This audit did not access production databases, customer content, secrets, Stripe, RevenueCat, App Store Connect, Play Console or deployment state.

The transition brief supplies proposed future scope. Existing feature documents and decisions describe current behavior. Earlier AI business-model sections in `design-doc.md` must not be implemented alongside the proposed no-AI direction. Approval of this audit should precede behavior changes; billing/data-retention decisions require their own explicit approval.

## 2. AI implementation and dependencies

All API paths below have prefix `/api/v1`.

### Backend request path

| Path / symbol | Actual behavior and transition dependency |
| --- | --- |
| `backend/routes/api.php` | `POST ai/ask`, `POST ai/summarize`, `GET ai/conversations/{id}` inside auth + tenant + workspace throttle + premium. Generation additionally has `throttle:ai` |
| `backend/app/Http/Controllers/AiController.php::ask/summarize/generate` | Validates one source or 1–10 distinct IDs, question up to 2,000 characters and optional conversation. Checks enabled/policy/provider, then consent, ownership and readable sources; fixes conversation source scope; creates/resolves conversation, reserves quota, calls provider and writes messages/tokens/metric |
| `backend/app/Services/GroundedAi.php::answer` | Keyword retrieval, at most 24 passages / 16,000 characters, sends JSON to configured OpenAI-compatible `/chat/completions`; 45-second timeout, 1,000 output tokens; validates exact quotation substrings. HTTPS outside permitted local/test loopback |
| `backend/app/Services/AiMeter.php` | Monthly `usage_counters` row locked during request reservation. PostgreSQL uses separate `metering` connection/transaction with tenant context, so a failed request can still consume an attempt. Tokens recorded separately after response |
| `backend/app/Http/Controllers/AiController.php::conversation` | Owner-scoped conversation/messages read. No rich history browser or history-export-specific endpoint found |
| `backend/app/Http/Controllers/AuthController.php::update`, `backend/app/Models/User.php` | `PATCH me` accepts `ai_consent`; user payload/casts retain it. Do not drop field while old clients and retention policy depend on it |
| `backend/app/Services/Metrics.php` | `ai_answer_received` increments content-free `usage_metrics` counts using monthly HMAC pseudonym. AI requests/tokens are private counters, separate from this aggregate table |
| `backend/app/Providers/AppServiceProvider.php` | AI limit 10/minute, workspace limit 120/minute; these are request limits, not commercial credits |

Generation is synchronous. `backend/app/Jobs/ExtractDocument.php` is a durable extraction job and checks cloud entitlement before processing; it is **not** an AI job. No dedicated AI job class, AI scheduler or AI credit-purchase worker was found in `backend/app/Jobs` or `backend/routes/console.php`. Keep extraction workers and source processing when removing AI. Verify deployment-specific workers and already-running HTTP requests separately before secret retirement.

### Persistence and lifecycle dependencies

- `backend/database/migrations/2026_10_14_000001_create_workspace.php`: `users.ai_consent`; `ai_conversations` (owner, title, source document); `ai_messages` (owner, conversation, role, content, model identifier, citations, token usage); `usage_counters` (owner, month, requests, tokens). Content tables have PostgreSQL FORCE RLS. Models are `AiConversation`, `AiMessage`, `UsageCounter`.
- `backend/database/migrations/2026_10_14_140109_create_subscriptions_and_cloud_migrations.php` adds conversation `document_ids` for multi-source scope. These historical migrations also create unrelated subscription/migration functionality: never delete or rewrite them for AI retirement.
- `WorkspaceController::export` explicitly exports conversations/messages; deleting classes/tables breaks existing recovery export.
- `WorkspaceController::deleteAccount` deletes user/files/tokens/sessions; database cascades remove AI records. `ai_conversations.document_id` also cascades on physical document deletion; `ai_messages.conversation_id` cascades on conversation deletion.
- `PurgeExpiredCloudContent` explicitly references `AiConversation`; document force deletion can cascade into history. AI history policy must account for account deletion, document purging, backups and the existing 90-day cloud recovery policy, not just hiding navigation.
- `backend/tests/Feature/WorkspaceTest.php`, `SubscriptionMigrationTest.php` and `backend/tests/Unit/SecurityTest.php` cover configuration/consent, citation integrity, usage, multi-source scope and foreign-owner denial. Keep legacy tests for supported rollout mode; add retirement-specific negative side-effect checks before retiring implementation tests.

### Configuration inventory (names only)

`backend/config/workspace.php` and `backend/.env.example`: `AI_ENABLED` (false by default), `AI_PROVIDER` (`disabled`; supported request path requires `openai-compatible`), `AI_BASE_URL`, `AI_API_KEY`, `AI_MODEL`, `AI_POLICY_APPROVED` (false), `AI_MONTHLY_REQUESTS` (30). `TELEMETRY_ENABLED` defaults true on the server; anonymous local mobile has no backend metrics path. No client AI API key or separate AI SDK dependency was found.

These defaults are not proof of production state. No actual `.env` values or secret values were read or copied for this audit.

## 3. Billing and entitlement inventory

### Current model and authorization

- `backend/app/Services/SubscriptionAccess.php::snapshot` selects an active/trialing subscription with `starts_at <= now < ends_at`, preferring the latest end. `kind` is paid/trial/promotional provenance, **not an AI tier**. Returned contract includes `active`, provider, kind, status, end, cancellation flag, retention end, management URL and checkout availability.
- `backend/app/Models/Subscription.php` and migration `2026_10_14_140109_create_subscriptions_and_cloud_migrations.php`: owner, provider, external ID, kind, status, start/end, `cancel_at_period_end`, `event_version`; unique provider/external ID; tenant RLS. Migration `2026_10_14_143237_add_billing_provider_customers.php` adds Stripe customer identity.
- `backend/app/Http/Middleware/RequireSubscription.php` is registered as `premium` in `backend/bootstrap/app.php`; inactive content requests receive HTTP 402 `subscription_required`. Content, organization, search, sync, migration and extraction entry points are inside the gate. AI does not add a separate subscription kind check.
- Authentication/`me`, billing, subscription management, `GET export` and `GET export/files/{id}` are authenticated/tenant-scoped outside premium. Preserve this explicit recovery exception after expiry. Do not move recovery into a new Pro-only route group.
- `apps/web/src/App.tsx` checks entitlement before loading the workspace; `SubscriptionGate.tsx` offers checkout, refresh, provider management and retained-cloud JSON download. `types.ts` defines current entitlement fields.
- `apps/mobile/lib/data/mode.dart` enforces a cached end-date lease; `repository.dart::cloudActive/localOnly/restoreMode/upgrade/sync` disables backend transport at expiry/local mode. `main.dart` manages account caches, explicit upgrade and subscriptions; `api.dart` blocks transport before HTTP. Preserve this boundary when adding flags or export.

### Provider paths

| Provider | Current path | Required change / risk |
| --- | --- | --- |
| Stripe checkout | `BillingController::checkout`, `POST billing/checkout` with UUID request ID. Server chooses one `workspace.billing.stripe_price`, owner customer, fixed return URLs and idempotency keys; active subscribers are directed to management | One price only; monthly/annual selection needs a server allowlist and compatible legacy price acceptance. Do not replace the sole accepted ID and inadvertently reject existing renewals |
| Stripe management | `POST billing/portal` creates a portal session for owner's customer | Monthly/annual changes depend on portal/provider setup; repository alone does not prove portal configuration or proration behavior |
| Stripe webhooks | `POST billing/stripe/webhook`: SDK signature verification; handles subscription created/updated/deleted; owner lock, customer/metadata match; current-state retrieval for non-deleted events; configured-price validation | Preserves cancellation through end; active/trialing grant, past_due otherwise denied, other statuses mapped expired. Extend price compatibility before new checkout prices. Test delayed delete/recreate, refund/chargeback effects, grace and lifecycle cases explicitly |
| RevenueCat | `StoreBilling` in `apps/mobile/lib/data/billing.dart`: explicit SDK configure/login as `reading-user-<id>`, current Offering's available packages, native purchase, restore and management URL | No concrete store SKU or Offering ID committed. Offering packages must actually grant configured entitlement; no lifetime products/AI packs should be offered. SDK success alone does not grant cloud |
| RevenueCat verification | `POST billing/mobile/refresh`; secret-authenticated `POST billing/revenuecat/webhook`; server API `/v1/subscribers/reading-user-<id>` under owner lock | Configured entitlement must have expiry; refunds/missing entitlement revoke; unsubscribe flag preserves paid-through access. Store grace, transfers and exact renewal behavior require sandbox evidence |
| Normalized adapter | `SubscriptionController::webhook`, `POST billing/webhook`: HMAC timestamp/body with five-minute tolerance, validated states/kinds, monotonically increasing `event_version` | Keep compatibility if deployed; do not use client-reported state as grant authority |
| Development | `GrantCloudSubscription`; manual cancellation only local/testing | No production automatic grant; no signup entitlement |

`BillingController::save` updates a subscription projection and increments `event_version`. The normalized adapter ignores stale versions. There is **no durable raw provider-event ledger** in the inspected schema: event versions are not a full billing history archive. Retain subscription rows and any provider-side/deployment event history; establish what extra reconciliation/audit history is required before changing billing. Do not claim replay/order coverage is complete from a current-state fetch alone.

Configuration names: `STRIPE_SECRET`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_ID`, `BILLING_WEB_URL`, `STRIPE_TRIAL_DAYS` (0; opt-in up to 30 days, only no subscription history); `REVENUECAT_SECRET_API_KEY`, `REVENUECAT_WEBHOOK_SECRET`, `REVENUECAT_ENTITLEMENT` (default `premium`); optional `BILLING_WEBHOOK_SECRET`, `BILLING_MANAGE_URL`; mobile public build keys `REVENUECAT_IOS_PUBLIC_KEY` / `REVENUECAT_ANDROID_PUBLIC_KEY`. Prices, tax display, actual products and offerings cannot be established from placeholders. €2.99/€29.99, alternative €3.99, seven-day trial and `workspace_pro` naming are not current commercial configuration.

Existing renewal cancellation is distinct from “Use local mode.” Account deletion refuses renewing active/trialing/past_due Stripe/RevenueCat subscriptions without provider-confirmed cancellation. Cloud purge defaults to dry-run, is not scheduled by source, preserves account/subscription rows and never touches device files. Keep those safeguards.

## 4. Export, canonical notes and reader dependencies

### Existing export paths and reusable pieces

| Implementation | What can be reused | Limits to preserve/document |
| --- | --- | --- |
| `apps/mobile/lib/data/store.dart::exportArchive` | ZIP `workspace.json` (`reading-workspace-local-v1`) plus `files/<document-id>.bin`; records, source text, annotation metadata and originals | Builds whole archive in memory. Uses visible `all(entity)` records, not a complete raw database backup; note tombstones, outbox, identity table and metadata are not all exported. No restore UI. Do not claim full round trip |
| `apps/mobile/lib/main.dart` settings | `FilePicker.saveFile` with ZIP bytes and fixed safe filename; available in local mode | Save-file flow exists; `receive_sharing_intent` is **incoming** URL capture, not outgoing file sharing. No outgoing share API/dependency found in `pubspec.yaml` |
| `WorkspaceController::export` / `GET export` | Owner JSON, documents with collections/tags, notes, highlights, progress, conversations/messages | Full result loaded into memory; default model queries omit soft-deleted records; no Markdown/TXT projection; originals separately downloaded |
| `SubscriptionGate.tsx::exportData` | Authenticated API → JSON Blob → object URL/download link → URL revocation | Useful browser download pattern; not streaming. Active Settings also has direct `/api/v1/export` download link in `App.tsx` |
| `WorkspaceController::file` | Owner check, decrypted bytes, MIME, private/no-store, nosniff; recovery alias outside premium | Separate original export; do not include complete originals in notes export by default |
| `shared_notes.dart`, `sharedNotes.ts`, backend `SharedNotes.php` | Canonical attachment matching, unambiguous legacy resolution and historical fallback conventions | Helpers are not portable-export serializers. Backend `adoptLegacy` mutates records and versions; never invoke it merely to export |
| `NoteEditor.tsx`, `richNote.ts`, mobile `note_editor.dart` | Existing supported Markdown body representation and visual editor behavior | Stored body is a string, not arbitrary executable HTML. Explicit saves matter; export should use saved state or an explicit save-and-export flow without silently persisting buffers |

### Canonical export design proposal (new, not implemented)

Approve a schema-versioned, platform-independent projection with shared fixtures before either platform serializer. Suggested fields: export schema version, scope, deterministic source/annotation ordering, source metadata, immutable note key where present, attachment context, authored body, exact quotation, original locator/hash, provenance state and include flags. This is a contract shared by PHP and Dart, not a new backend dependency for local mode.

- Scopes: current source (all/selected annotations), writing document, and collection if approved for MVP. Resolve collection membership against the full local/cloud dataset, not just the currently loaded page. Selection IDs must be validated against the requested scope and tenant.
- Source notes carry `metadata_json.note_key` and `source_reference` (title, URL, hash, quotation and locator); highlights have `selected_text`, `note_text` and `locator_json`. Include both forms of authored commentary without accidental duplication or dropping highlight-only notes.
- Drafts are notes with `metadata_json.kind=draft`, body and `references[]`. Attachments refer to canonical keys; independent duplicates have distinct keys. Reuse live canonical content when uniquely resolvable; retain attachment context for every use; deduplicate only canonical note content. Do not identify equality by title or body alone.
- New attachments deliberately omit copied `quoted_text`; resolve the canonical note to obtain its original quotation. Older attachments retain `note_body` and quotation snapshots; deleted/ambiguous canonical notes become labeled historical copies. If no quotation survives, mark it unavailable rather than reconstructing it from changed source text.
- `draftAuthoredBody` hides exact legacy auto-appended blocks for display while preserving stored prose. Export needs explicit fixtures around this projection: blindly copying it could suppress matching user prose. Never rewrite the stored draft or run legacy adoption during export.
- Normal source/draft export should omit deleted canonical notes and inactive highlights as live entries while preserving reachable historical attachment snapshots. Keep raw recovery export separate; its current completeness limitations are not solved by notes export.
- Quotation source is saved `selected_text` / `source_reference.quoted_text`, not reader reflow or a fresh website fetch. `locator_json` uses Unicode code-point offsets, exclusive end, passage ID and content hash. Web selections require UTF-16 conversion; mobile reflow/page-margin filtering must map to original text. Stale hash/range or `metadata_json.locator_stale` must be represented honestly.
- Deterministic order needs explicit source tie-breakers, passage/page and offsets, then stable annotation identity; handle missing locators without inventing locations. Preserve exact Unicode, combining marks, RTL, line breaks and body formatting; define escaping versus supported authored Markdown, UTF-8/BOM/line-ending policy, missing metadata, URL sanitization, safe filenames and output limits.
- Markdown then TXT; PDF and structured bundle manifest are optional later work. A manifest version does not imply supported import/restore. Do not re-fetch sources or include complete originals by default.
- Local serialization reads SQLite without `api.call`, SDK configuration or telemetry. Cloud projection authorizes every source/note/collection and every resolved attachment, with tenant context and bounded iteration; proposed `POST exports/notes` remains Pro-only, unlike existing owner recovery export.

### Reading-to-writing baseline

`apps/mobile/lib/widgets/workspace_note_editor.dart`, `note_reference_button.dart`, `source_notebook_entry.dart`, `repository.dart`, and web `App.tsx` / `sharedNotes.ts` already support source notebooks, See reference, Go to passage, shared-note edits, attaching existing notes and independent duplicates. `backend/WorkspaceController` implements append/duplicate/version checks. These are existing features to regression-test, not blank-slate tasks.

Reference navigation passes passage IDs; not every reference action validates the current hash/exact range before navigation. A passage ID alone can survive re-extraction with different text. Strengthen the boundary to show “Source position unavailable” and offer source-level navigation when stale; never imply an unrelated position is valid. Preserve device checkpoint versus synchronized progress separation (`reading_checkpoint.dart`, web `devicePreferences.ts`), lazy reader, reflow, repeated margins, paging, selection gestures and explicit editor buffers.

## 5. Storage accounting and migration constraints

There is no exact per-account storage-usage meter in the current implementation. `usage_counters` measures AI, `usage_metrics` measures aggregate events, and `migration_batches.manifest[].file_size` is an upload integrity declaration, **not** a durable committed usage total. `documents` has `file_storage_key` but no authoritative byte-size column. Cloud storage is private encrypted file content via `Crypt::encryptString`; physical encrypted bytes differ from original plaintext bytes.

Current limits:

- Cloud direct imports: `WORKSPACE_MAX_FILE_KB` via `workspace.max_file_kb`, default 20,480 KiB (20 MiB). `WorkspaceController::upload` writes a new UUID storage object before creating the document; extraction is queued after commit. Cleanup after storage/transaction failure is not a quota ledger.
- Local imports: hard 20 MiB in `repository.dart`; article fetch 2 MiB/four redirects; bounded EPUB expansion/entries/chapters in `LocalContent`. No total local capacity quota.
- Migration: manifest up to 20,000 records; original declared size up to 20,971,520 bytes; migration upload hard 20,480 KiB independently of the configurable direct-import limit; 50 records per API request, client batches of 25; payload JSON maximum 4,000,000 characters with additional entity limits (`WorkspaceMigration::validateRecord`), including note body 100,000 and extracted text 2,000,000 characters.
- Notes/highlights list and existing JSON/ZIP export are unpaginated/in-memory boundaries. Enabling a large byte allowance does not remove those limits.

Future 5 GiB proposal = 5 × 1024³ = 5,368,709,120 original-file bytes. Approval must define logical accounting separately from physical operations: live originals, soft-deleted retention, completed/staged migration objects, replacements, retry duplicates, orphan files, derived text, DB rows, backups and temporary export files. Soft delete currently retains original objects. Migration staging keys can become document originals at completion; do not count the same storage key twice or delete it as abandoned staging. `MigrationController::start` removes completed batch records for the same workspace; object cleanup needs reference awareness.

Recommended later design: additive original-object inventory/size metadata plus per-account reservation/usage state, with provenance for verified backfill; preflight full migration before upload and atomic reservation/commit checks under an owner lock. Idempotent retries/replacements, dedup policy, stale reservation release and reconciliation must be designed together. Avoid deriving plaintext size from encrypted object length. Backfill from trustworthy manifest or controlled decryption/counting without content logs; unknown objects must not silently count as zero. Run report-only reconciliation before enforcement. At quota, block increases only; keep reading, editing existing notes, deletion and recovery export accessible. Rollback disables enforcement without dropping inventory or user data.

Migration invariants already implemented in `apps/mobile/lib/data/migration.dart`, `repository.dart`, `store.dart`, `MigrationController` and `WorkspaceMigration`:

1. Stable workspace and per-record UUID identities independent of server/SQLite integers; immutable saved snapshot contains exact local/upload JSON and file/payload hashes.
2. Pending migration pauses normal edits, retains SQLite/originals and can resume or return to local mode. Missing originals, hash mismatch, expiry and conflicts stop switching.
3. Server validates full manifest and relationships, imports atomically with ownership/cloud-version checks, preserves exact extraction instead of re-extracting, and stores unknown metadata snapshots.
4. Client requires every mapping/record acknowledgement, rejects duplicate mappings/concurrent row/file changes, and remaps records/files/relations in one SQLite transaction before synced mode.
5. Notes use durable tombstones (`deleted_at`) in raw snapshot reads; normal `all/get` hide them. Export must not resurrect them. Legacy outbox support still exists alongside new snapshot reconciliation.
6. Anonymous default `reading_local.db`; legacy `reading_<user-id>.db` and saved account database paths can be reopened. First cloud owner binds workspace; sign-out preserves account cache and selects separate anonymous storage. Two populated local databases are not auto-merged.

Do not insert quota rejection only at migration completion after accepting the whole upload. Preflight/reservation must precede bytes; failure must leave local editing/recovery and saved migration state safe, with no partial synced activation. Existing snapshot conflict-merge UI and automatic orphan cleanup remain limitations.

## 6. User-facing copy and locale inventory

| Location | Current references to retire/update |
| --- | --- |
| `apps/mobile/lib/main.dart` | “Cloud sync & AI subscription”; cloud/AI purchase disclosure; indexed AI navigation label/tab and local upsell; Settings consent/provider disclosure; per-source Ask/Summarize controls, question and result/citation state |
| `apps/mobile/lib/multi_source_ai.dart` | Ask across ten sources, consent instructions, selected-source Ask/Summarize, answer/error states |
| `apps/web/src/App.tsx` | AI assistant navigation/view; reader AI tab; Ask/Summarize and provider disclosure; Privacy and AI / consent; export label mentioning conversations |
| `apps/web/src/MultiSourceAi.tsx` | Multi-source selector, consent/provider explanation, Ask/Summarize labels and insufficient-evidence copy |
| `apps/web/src/SubscriptionGate.tsx` | Subscription copy promises web workspace and AI; current cloud/trial/recovery terminology |
| `apps/web/src/App.css`, `types.ts` | `.ai-answer`, `Answer`, `Citation`, `User.ai_consent` supporting UI/contracts; remove only when consumers are migrated |
| Backend controllers/services | AI configuration/consent/quota/provider messages, conversation titles and response errors. Preserve stored historic titles/content; replace new retirement response copy |
| Product/technical docs | `README.md`, `design-doc.md`, `docs/project-brief-for-go-to-market.md`, `architecture.md`, `api.md`, `status.md`, `testing.md`, `deployment.md`, `release-checklist.md`, feature AI/subscriptions/authentication/privacy and decisions 001/003 |

English is the implemented application copy found. Spanish/Italian client catalogs were not found (`*.arb`, i18n/locale filename inspection and client source inspection); no other supported UI locales were established. `users.locale` defaults `en`, `PATCH me` accepts a string, and backend `APP_LOCALE` exists; neither translates current client literals. Italian documentation includes `docs/android-installazione.md`. Do not describe EN/ES/IT support as shipped.

Proposal: small localization foundation for affected controls, with EN/ES/IT catalogs and explicit fallback policy, followed by copy replacement in both clients. Decide whether full-app localization is required at launch; it is larger than translating export dialogs. Preserve historical decision documents as dated context; add superseding ADRs and fix current product claims. Existing architecture/release documents contain stale “out of scope” claims about features now implemented; reconcile from source and dated tests, not their oldest status counts.

## 7. Safe deprecation, privacy and rollback

### Release-state branches requiring evidence

**If there are no public users or subscriptions:** founder/operator supplies dated evidence from release/distribution status, authoritative provider subscription/product records and controlled aggregate database counts for histories/subscriptions. Repository absence is insufficient. Then approve no-AI launch configuration, keep existing internal/test data intact, and validate billing/export in sandbox before public rollout. No automatic table deletion follows from this branch.

**If public users, paying AI users or conversation data exist (or status is unknown):** preserve contracts/records, paid-through access and content; prepare founder-approved notice, timing, consent/refund or replacement-benefit policy and platform/payment review before disabling a purchased capability or changing recurring contracts. Retain owner conversation export/recovery, including after expiry as authorized by the existing recovery policy. Add specific history access/export if hiding UI makes promised access insufficient. Do not automatically change product, price, entitlement kind, consent value or renewal terms. Unknown status follows this conservative branch.

Conversation lifecycle needs a separate approved rule: readable archive/export, retention duration, deletion request behavior, existing purge/cascades, backup expiry and eventual schema cleanup. Hiding AI or changing a flag is never authorization to purge data. Existing account deletion remains an explicit owner action with billing safeguards.

### Proposed rollout controls

| Control | Current state | Proposed use |
| --- | --- | --- |
| `AI_ENABLED` / policy approval | Existing generation config gate, disabled by example defaults; returns generic 503 when not configured | Keep operational kill switch; add explicit retirement policy before validation/reservation/conversation creation/provider calls, with stable JSON code such as HTTP 410 `ai_retired`. Retain auth/tenant boundary. Under existing premium nesting, inactive callers still get 402 unless an approved compatibility contract says otherwise |
| AI client visibility | No dedicated shared retirement capability found | Remove navigation/reader/settings/purchase promises. If retaining a rollout flag/capability for managed legacy access, default safe, use cached/static local defaults and never fetch flags on anonymous startup. Server retirement stays authoritative |
| Pro alias and billing variants | `active`/`premium`, one Stripe price | Add compatible capability naming and accepted-price mapping before clients/new products. Separate selected checkout price from legacy accepted prices; retain existing provider history |
| Portable export | Absent for Markdown/TXT | Independently disable faulty new export UI/endpoint while preserving ZIP/JSON recovery. No rollback may require dropping notes or altering source data |
| Quota enforcement | Absent | Separate accounting/report-only/enforcement controls. Enable only after backfill, concurrency, migration preflight and operational acceptance |

Proposed feature flag names/API response shape are design work, not applied settings. Do not add an AI “rollback” that silently resumes private provider processing, billing or consented functionality contrary to the approved customer policy. Rollback must preserve records and recovery; restored processing requires explicit authorization and valid consent/provider policy. A flag change cannot cancel an already in-flight provider request: quiesce/drain requests before claiming no processing remains, then retire secrets through deployment secret management without printing them.

Security/privacy requirements for implementation:

- Local export is entirely offline for available content; no billing SDK or flag-fetch dependency. Outgoing sharing is an explicit user action and destination privacy terms apply. Temp files must be app-controlled, share only selected files, handle canceled shares and cleanup without deleting originals.
- Cloud export scopes and every attachment/source resolver require ownership plus RLS. Preserve authenticated expired-owner recovery. Temporary/streamed downloads need correct content type, safe Content-Disposition, no-store and no content-bearing logs/analytics.
- Treat source titles, URLs, quotes and note bodies as untrusted data. Escape generated structure, prevent executable preview HTML and unsafe link/filename construction, never request destination account scopes or auto-upload.
- Keep application-key encryption and tenant controls; neither cloud processing nor SQLite is zero-access/end-to-end encryption. Preserve encryption keys needed by originals and backups while retiring unrelated AI secrets.
- Remove AI metrics emission only after generation is blocked; retaining aggregate historic counts is a separate retention decision. No AI provider/usage reservation may occur during export.

## 8. Regression risks and required evidence

| Risk | Regression acceptance |
| --- | --- |
| Hidden UI leaves old clients generating AI | Direct ask/summarize calls get stable retirement response with valid authenticated entitled fixture; no conversation/message/counter/metric changes and no HTTP provider calls; malformed bodies cannot bypass retirement |
| Renaming `kind` or replacing accepted provider IDs revokes paid users | Preserve paid/trial/promotional, start/end and cancellation semantics; legacy/new monthly/annual prices, duplicate/out-of-order notifications and purchase restore verified authoritatively |
| Moving all routes behind Pro blocks recovery | Expired owner can JSON-export and download own originals, manage billing/delete subject to safeguards; cannot use normal library/sync/export-notes or another user's content |
| Removing AI tab shifts mobile integer navigation indexes | All destinations, selected index, back navigation and source drawer still work in local, migrating and synced modes |
| Export duplicates/drops shared or historic work | One canonical note in two drafts, independent duplicates, deleted/ambiguous canonical snapshot, compact references, legacy embedded text, standalone notes, highlight-only commentary and missing quote all covered |
| Reflow/stale locator fabricates quotation or jumps to wrong passage | Emoji/combining/RTL fixtures preserve exact saved quotations/code-point offsets; stale/missing locator labeled; original text/hash unchanged through export/re-extraction |
| Export silently saves or discards editor buffers | Explicit saved-version preview; cancel/export errors retain unsaved editor buffer; save-and-export has version conflict behavior |
| Large exports exhaust memory or leak private temporary data | Bounded projection/iteration, large synthetic fixture, authorized streaming/download, cancel/retry cleanup; no source fetches/content logs |
| Quota races or migration partial activation | Concurrent uploads/reservations, replacement/retry/delete/backfill, full-manifest preflight, interruption/expiry and complete acknowledgement; bytes/local rows/tombstones retained on every failure |
| Cleanup breaks export/purge or historical references | Dependency search plus old-schema recovery and mixed-version tests before deleting AI imports/classes; no destructive down migration used as rollback |

### Audit verification executed

| Command / inspection | Result on 2026-10-20 |
| --- | --- |
| `git status --short`, `git log -1`, tracked diff inspection | Initial only untracked brief; base `025565d`; no application edits made |
| `(cd backend && APP_ENV=testing DB_CONNECTION=sqlite DB_DATABASE=:memory: DB_URL='' php artisan test --compact)` | **66 passed, 380 assertions**. Existing PHPUnit configuration uses SQLite memory and mocked provider requests; this does not verify PostgreSQL RLS or production data |
| `(cd apps/web && npm test)` | **49 passed in 3 files**. Node emitted a `--localstorage-file` warning; suite passed |
| `(cd apps/mobile && flutter test --no-pub)` | **Could not start**: Flutter SDK attempted writes to `/opt/homebrew/share/flutter/bin/cache/engine.stamp.tmp.*` and `engine.realm`, denied by filesystem sandbox. No mobile pass claimed; no escalation or SDK changes made |
| `git diff --check` | Passed before audit creation; repeated for delivery |

No new tests are needed for this documentation-only change. Existing tests establish a baseline, not acceptance of future behavior. This audit did not run build/lint/analyze, PostgreSQL verification, provider sandbox, native builds, actual sharing, NotebookLM imports or infrastructure/restore checks. Historical counts in `status.md`/`testing.md` are dated evidence, not this run's results.

For subsequent behavior PRs, use focused suites first, then the repository's release checks: backend tests; web `npm run build`, `npm run lint`, `npm test`; Flutter analyze/tests with a writable SDK; `php scripts/verify-postgres.php` only against an approved test instance/runtime identity. Do not run production migrations or purge commands as verification. Record real device/provider evidence separately from mocks. NotebookLM file interoperability must be checked against its documentation at implementation time and a controlled sample; this audit makes no import-support claim.

## 9. Small implementation tasks and dependency graph

These are proposed PR-sized tasks, **not authorization to execute them now**. New filenames below are suggestions; existing paths identify actual edit targets. Every behavior PR must update its relevant feature document with user behavior, contracts, implementation, validation and limitations. Add an ADR under `docs/decisions/` for approved architectural changes; do not rewrite history. Each task ships with its own tests and rollback notes.

```text
T00 decisions/evidence ── T01 retirement contract ── T02 web AI UI
                                  │              └─ T03 mobile AI UI
                                  └─ T04 entitlement alias
T00 ── T05 export specification ── T06 PHP serializer ── T10 cloud API ── T11 web UX
                           └───── T07 Dart serializer ── T09 mobile UX
T00 ── T08 affected-copy localization ── T02/T03/T09/T11 final copy
T05 ── T12 navigation safeguards
T00 + T04 ── T13 billing variants ── T14 commercial clients/provider acceptance
T00 ── T15 accounting/report-only ── T16 quota/preflight enforcement
T01–T14 + approved lifecycle ── T17 AI cleanup
accepted launch tasks (+ T16 only if quota promised) ── T18 release verification
```

T01–T04 and T05–T12 can be developed independently after approval; deploy APIs before clients that need them. T15/T16 are optional and must not delay free portable export unless quota is explicitly required for launch. Existing-user policy gates the actual retirement/billing rollout even if code is ready.

### T00 — Approve decisions and collect release-state evidence

- Files: new no-AI/export ADR(s), this plan; current `docs/features/ai.md`, `subscriptions.md`, `privacy-data.md` policy notes. Schema: none.
- Deliverable: answer section 10, owner/date/evidence for production status and retention, exact entitlement/export contracts and staged rollout. No runtime/provider mutations.
- Validation/manual: founder reviews policy and public claims; operator establishes aggregate subscriber/history/product evidence without exporting private content into Git.
- Deployment/rollback: docs only; revise decisions if scope changes. No destructive or billing action before approval.

### T01 — Server AI retirement contract, retaining data

- Files: `AiController.php`, `config/workspace.php`, `backend/.env.example`; route/middleware placement only if approved; existing backend AI/security tests; `docs/features/ai.md`, `docs/api.md`. Schema: none.
- Tests: retirement with valid and invalid bodies, both generation endpoints, auth/tenant/entitlement behavior, zero provider calls/counter reservations/message/metric writes; history remains owner-exportable. Keep separate configured/legacy tests if rollout retains that mode.
- Manual: direct old-client requests and existing recovery download. Deployment: backend first, activate only per customer policy. Rollback: retain rows/config and approved access policy; no automatic provider reactivation.

### T02 — Remove web AI controls

- Files: `App.tsx`, `MultiSourceAi.tsx`, `App.css`, `SubscriptionGate.tsx`, relevant tests and safely unused types; AI/subscription/authentication feature docs. Schema: none.
- Tests/manual: no AI navigation/reader/consent/purchase promise, no AI calls; existing notes/draft/reader/account-switch/expiry exports work, keyboard and responsive checks. Depend on T08 for final translated copy if included.
- Deployment: after T01 backend contract. Rollback: previous client remains server-blocked; restore recovery independently of AI processing.

### T03 — Remove mobile AI controls and indexed navigation

- Files: `main.dart`, `multi_source_ai.dart`, workspace/widget tests; same feature docs. Schema: none; do not touch SQLite identities or migration records.
- Tests/manual: all remaining tab indexes/actions/back flow, source drawer/selection/drafts, anonymous startup and airplane-mode capture/read/ZIP export with transport forbidden, migrated and expired account state. Native visual/accessibility check.
- Deployment: after T01; final copy depends on T08. Rollback: retain backend block and data; no forced database downgrade.

### T04 — Compatible Workspace Pro capability naming

- Files: `SubscriptionAccess.php`, `RequireSubscription.php`, `types.ts`, mobile `mode.dart` only if contract requires it; entitlement tests; subscription/API docs and ADR. Schema: none expected.
- Tests/manual: compatible `active` snapshot plus any additive capability, unchanged paid/trial/promotional time bounds, owner recovery and extraction gates, older client lease parsing. Do not rename stored `kind` or require AI consent for ordinary cloud work.
- Deployment: additive server first, clients later; keep `premium` alias/provider mapping until safe. Rollback: remove additive display/field use, preserve authoritative entitlement semantics and rows.

### T05 — Export specification and shared fixtures

- Files: new `docs/features/portable-export.md`, export ADR, `docs/api.md`, `docs/README.md`, proposed `fixtures/portable-export.json`; annotations/privacy/local-first docs links. Schema: versioned export DTO only, no database migration.
- Tests/manual: review fixture expected outputs for every section 4 edge case; include inclusion flags/selected IDs, deterministic ordering, encoding/escaping and bounds. Founder signs off collection scope, draft appendix, legacy prose handling and missing provenance.
- Deployment/rollback: contract/fixtures only; revise before publishing clients if unresolved. No serialization side effects.

### T06 — Pure PHP Markdown/TXT export projection

- Files: proposed `backend/app/Services/PortableNotesExport.php`, focused unit/domain tests consuming fixtures, portable-export/annotations docs. Schema: none.
- Tests/manual: exact strings/Unicode, historical/canonical/dedup semantics, safe URLs/filenames, flag combinations, bounded iteration and errors. Synthetic output review; no routes or provider calls.
- Deployment/rollback: unused service first; safe to revert while API remains absent/disabled. Do not call mutating legacy adoption helpers.

### T07 — Pure Dart local export projection

- Files: proposed `apps/mobile/lib/data/portable_export.dart`, SQLite adapter in `repository.dart` if needed, fixture/domain tests, portable-export/local-first docs. Schema: none expected.
- Tests/manual: semantic parity with T06 fixtures, offline/expired/migrating reads, selected-source ownership within active local workspace, hidden tombstones/historical snapshots and retained raw bytes. Test full collection beyond UI page.
- Deployment/rollback: serializer first with no UX; revert without touching existing ZIP format or local records.

### T08 — Localization foundation for affected controls

- Files: proposed web message catalogs/helper and mobile localization resources/wiring; `App.tsx`, `SubscriptionGate.tsx`, `main.dart` only where necessary; copy tests; relevant feature docs. Schema: none; user locale contract remains compatible.
- Tests/manual: EN/ES/IT fallback, locale choice/persistence, screen-reader labels and longer strings; explicitly record any untranslated existing screens. Avoid backend flag/locale fetch on local startup.
- Deployment/rollback: ship fallback before translated feature consumers; preserve old locale values. Full-app translation is a separate task if approved.

### T09 — Mobile preview, save and outgoing sharing

- Files: export dialog/action widgets, `main.dart`, `workspace_note_editor.dart`, collection/source entry points; `pubspec.yaml`/lock and native configuration only for an approved sharing dependency; mobile tests; portable-export/privacy docs. Schema: none.
- Tests/manual: T07 output preview/options/all-selected annotations; safe app-owned temp files, save and share canceled/retried, cleanup, large source, no login/backend/SDK/AI. Run real Android/iOS share/save and app termination checks; test explicit-save/version handling.
- Deployment: T07/T08 first; approve dependency per backend/workspace conventions where applicable. Rollback: disable new controls, retain ZIP save and originals. Never clean up source originals as temp output.

### T10 — Authorized bounded cloud notes export endpoint

- Files: proposed export controller/request/service adapter, `routes/api.php`, rate limiter, API/feature tests, portable-export/privacy/API docs. Schema: none for bounded synchronous/streamed MVP; an async-job design requires separate review if needed.
- Tests/manual: Pro gate plus every nested ownership check, foreign collection/note/attachment denial, all/selected validation, no provider calls/metering, output limits and correct MIME/filename/no-store; expired JSON/original recovery still works. Test PostgreSQL RLS on approved test DB.
- Deployment: backend after T06 and approved contract; no client dependency until live. Rollback: disable new endpoint/feature only; keep old recovery routes and data.

### T11 — Web notes/draft/collection export UX

- Files: proposed export dialog/download utility, `App.tsx`, `types.ts`, styles/tests; portable-export docs. Schema: none.
- Tests/manual: T10 request options, preview, saved/unsaved behavior, safe filenames, MIME and object URL cleanup, unauthorized/expired errors, accessible keyboard/responsive dialog. Browser sharing optional and feature-detected; download remains available.
- Deployment: after T10/T08. Rollback: hide new actions; retain account JSON/original export. No automatically dispatched external uploads.

### T12 — Validate reference navigation without changing note identity

- Files: web `App.tsx`/reference helpers, mobile reference/editor widgets/reader handlers, fixtures/tests; annotations/reading docs. Schema: none.
- Tests/manual: current hash/range navigation, re-extraction with reused passage ID, missing/deleted source, compact/historical attachments, source-only fallback; explicit editor saves, checkpoints and synchronized progress unaffected.
- Deployment: independent of commercial rollout after T05 semantics. Rollback: retain references/source navigation; no stored locator rewrite or note cloning.

### T13 — Server billing interval selection and legacy price mapping

- Files: `BillingController.php`, `SubscriptionAccess.php` if needed, `config/workspace.php`, example env, `BillingProviderTest.php`; subscriptions/API/setup docs and ADR. Schema: none required for interval-to-price config; any durable event ledger is an additive separately scoped design, not a destructive subscription rewrite.
- Tests/manual: approved monthly/annual server selection, unknown client interval, legacy accepted renewals/deletes, customer isolation, idempotency, provider reordering, no checkout-return activation, trial off by default/eligibility. Review existing contract and refunds before provider changes.
- Deployment: accept legacy plus new IDs before enabling checkout; operators configure sandbox first. Rollback: stop new offers/checkout, retain accepted legacy/new IDs for already-sold contracts and verified paid-through access.

### T14 — Commercial client presentation and provider acceptance

- Files: web subscription/settings UI, mobile subscription dialogs/`billing.dart` only as needed, localized resources/tests, subscription/release docs. External changes: approved Stripe prices/portal and RevenueCat/store offerings, separately recorded outside Git secrets. Schema: none.
- Tests/manual: one Workspace Pro card, monthly/annual total price/renewal/tax/provider disclosures, restore on fresh device, interval changes, cancel/refund/chargeback/payment failure/grace/expiry and expired recovery. Real sandbox evidence on both stores and Stripe; no live customer migration without policy approval.
- Deployment: T04/T13 before clients/provider offers; trials only when explicitly approved. Rollback: withdraw new offers, preserve contracts, restore and management. Local mode never masquerades as cancellation.

### T15 — Additive storage inventory and report-only reconciliation

- Files: proposed storage-accounting service/command/models and **new additive migration(s)** for original size/object and reservation/usage metadata; controlled backfill tests; capture/migration/subscription/privacy docs and ADR. Do not edit historical migrations.
- Tests/manual: original versus encrypted byte counts, trusted manifest/decrypt backfill, soft deletes, shared staging/document keys, retries/replacements/orphans; dry-run reconciliation against controlled fixtures, no content logs. Approve exactly what counts and operational costs first.
- Deployment: additive schema, report-only code, bounded backfill, reconcile; no blocking quota yet. Rollback: disable accounting writes/backfill as appropriate, retain additive columns/ledger and originals; no drop-table rollback.

### T16 — Quota reservation, migration preflight and usage UX

- Files: `WorkspaceController::upload`, `MigrationController`, `WorkspaceMigration`, T15 service; mobile migrator/repository and upgrade UX, web usage display; concurrency/API/mobile tests and relevant feature docs. Schema: additive reservation indexes/fields only if T15 contract requires them.
- Tests/manual: full migration preview before bytes, owner-lock concurrent capacity recheck, idempotent retries, replacements/deletion/expiry/stale reservations, failure after object write; local data never discarded or partially synced. At limit notes/read/export/recovery still work. PostgreSQL concurrency and interrupted native migration acceptance required.
- Deployment: server reservation/preflight + report reconciliation before enforcing; clients consume compatible error/usage contract; 5 GiB promise only after acceptance. Rollback: disable enforcement, keep ledger and local snapshots; reconcile reservations without deleting user originals.

### T17 — Retire unused AI implementation and approved data lifecycle

- Files: AI services/controller/models/routes/config/limiter/metrics imports, account export/purge references, client types/styles/dependencies only if unused, tests, privacy/deployment/release docs; new lifecycle ADR. Schema: **none by default**; any eventual conversation/consent/counter removal needs a separate approved, backed-up lifecycle migration after export/retention acceptance.
- Tests/manual: dependency search, old-client retirement response, owner history archive/recovery, account deletion/purge under explicit policy, no AI network calls/background execution; no ordinary extraction regression. Drain in-flight generation and verify deployment jobs before secret removal.
- Deployment: after T01–T14 acceptance and customer/data-policy milestones. Keep compatibility retirement routes as long as agreed. Rollback: code/config compatibility and recoverable backups, not unapproved resumed AI or schema rollback that destroys data. Remove deployment secrets through secret manager; retain encryption keys.

### T18 — Release evidence and current documentation reconciliation

- Files: `docs/status.md`, `testing.md`, `release-checklist.md`, `architecture.md`, `deployment.md`, `project-brief-for-go-to-market.md`, `design-doc.md`, README and affected feature docs. Schema: none.
- Tests/manual: full approved launch journey import → highlight → annotate → attach → reopen source → Markdown/TXT export on web/Android/iOS; offline anonymous instrumentation, billing lifecycle, RLS, large-library bounds and restore drills. Use nonprivate samples for optional destination import checks. Record exact commands/build versions/provider/device results and remaining limits.
- Deployment: only accepted tasks and approved customer notices; optional PDF/full bundle/free-web/quotas excluded unless separately approved. Rollback: flags/compatible APIs/previous clients, originals/notes/history retained. Passing mocks never marks store or production acceptance complete.

## 10. Founder decisions required before implementation/rollout

1. **Release and users:** Is any build public, and are there paying subscribers, active trials/promotions, AI conversations or externally managed subscriptions? Who supplies dated provider/deployment evidence? Unknown means preserve the existing-user policy branch.
2. **Existing customer transition:** Approve notice date, paid-through treatment, consent/refund/benefit migration and platform review before removing a purchased AI capability or changing recurring contracts. What history access must remain after AI UI removal and expiry?
3. **History retention:** Approve conversation export/archive/deletion, interactions with document/account deletion and 90-day cloud retention, backups and eventual cleanup. Until answered: retain schema/records and do not schedule purges.
4. **Prices and trial:** Approve €2.99/month and €29.99/year or a separate €3.99 experiment, exact provider/tax display and interval-change policy. Launch without a new trial unless seven-day eligibility is explicitly approved; do not enable existing trial config by assumption.
5. **Entitlement compatibility:** Approve Workspace Pro display name and optional `workspace_pro` capability alias while retaining `active`, paid/trial/promotional provenance, `premium` middleware/RevenueCat compatibility and existing accepted price IDs.
6. **Export MVP:** Confirm current-source and writing-document exports; include full collection now or later? Approve single draft file with attached-notes/reference appendix versus separate bundle files, historical snapshot labels and legacy embedded-prose projection. PDF remains deferred.
7. **Storage:** Approve whether 5 GiB ships at all, exact accounting/retention/dedup/reservation policy and costs. No quota enforcement or public allowance promise until accounting/preflight pass acceptance.
8. **Web and localization:** Confirm Pro-only web and defer free web; decide affected-feature EN/ES/IT versus full-app localization launch scope. The latter is additional work beyond existing locale fields.
9. **Compatibility window and rollout:** Approve retirement response shape/status/gating, old-client support period, flag ownership, and release ordering/rollback authority. Which production environments must be audited for active requests/jobs/provider secrets?

**Phase 0 stop gate:** review and approve this audit/task sequence and resolve the relevant decisions before T01 or other behavior work. No application implementation, billing changes, data deletion or migration execution is part of this delivery.
