# **Reading Workspace**

> Approved override (2026-10-23): two independently movable projects, `cloud/` (Python FastAPI/SQLAlchemy/Alembic API and worker, React/TypeScript web, PostgreSQL) and `mobile/` (standalone Flutter/SQLite). Mobile has no backend/account/billing/AI/telemetry flow, including restored sessions and background deliveries. Web/cloud content requires a separately active subscription. Future mobile integration uses versioned HTTP APIs and complete snapshot acknowledgement before enabling sync. Preserve every existing original, source, annotation and recovery snapshot. Earlier cross-device/native billing descriptions below are future plans, not currently available mobile behavior. See [decision 022](cloud/docs/decisions/022-python-and-independent-projects.md), [cloud setup](cloud/README.md) and [mobile setup](mobile/README.md).


> Approved architecture update (2026-10-14): mobile is free forever, anonymous and entirely local (SQLite, on-device extraction, PDF/EPUB/TXT, annotations, organization, search and local export). Free mode makes no backend/AI/telemetry calls. Web requires login and an active paid/trial/promotional subscription. Account creation alone grants no cloud access. Upgrade uses a resumable complete-snapshot migration before enabling sync. Cancellation preserves paid-period access, then returns mobile to local mode; cloud recovery retention is 90 days. Billing: Stripe web, RevenueCat native. This supersedes conflicting account-required/cache-only assumptions below. See [tier decision](cloud/docs/decisions/003-local-free-cloud-subscription.md), [migration](cloud/docs/features/local-cloud-migration.md) and [implementation status](cloud/docs/status.md).


## **Product Design Document**

**Version:** 2.0  
**Status:** Product specification  
**Platforms:** Android, iOS, Web  
**Backend:** Python FastAPI API
**Database:** PostgreSQL  
**Local storage:** SQLite  
**Mobile framework:** Flutter  
**Web frontend:** React \+ TypeScript  
**Business model:** Freemium with premium AI features

---

# **1\. Product Overview**

## **1.1 Vision**

Reading Workspace is a cross-platform workspace for reading, saving, annotating, organizing, and understanding digital information.

The product helps users transform fragmented online content, PDFs, research papers, and work documents into a searchable personal knowledge base.

Users should be able to capture an article from the web, read it later in a distraction-free environment, highlight important passages, add notes, connect it to other sources, and ask AI questions grounded in the saved material.

The product is available through:

* A native-feeling mobile experience on Android and iOS.  
* A web application accessible from desktop and mobile browsers.  
* A web capture workflow that lets users save articles from websites and other applications.

The product should provide a consistent experience across devices without requiring users to manually transfer their notes or reading progress.

## **1.2 Product principles**

1. **Capture quickly:** saving an article should take as few steps as possible.  
2. **Read comfortably:** prioritize readable typography, clean layouts, and minimal distractions.  
3. **Preserve source provenance:** notes and AI-generated claims must remain traceable to original sources.  
4. **Work across devices:** saved content, highlights, notes, and reading progress should synchronize.  
5. **Support offline reading:** previously downloaded content should remain accessible without a connection.  
6. **Respect user ownership:** users should be able to export their data and delete their account.  
7. **Use AI as an assistant:** AI must support understanding and discovery, not replace the original source.  
8. **Capture without friction:** the product should fit naturally into browser and mobile sharing workflows.

## **1.3 Target users**

### **Students**

People reading lecture materials, academic articles, books, and PDFs who need to collect information and prepare notes.

### **Researchers**

People working with academic papers, technical documents, reports, and multiple related sources.

### **Professionals**

People reading industry articles, documentation, reports, newsletters, and work-related material.

### **Knowledge workers**

People who continuously collect online information and want to organize it into a searchable knowledge base.

## **1.4 Core problems**

* Useful articles are scattered across browser tabs, bookmarks, messages, and reading-list services.  
* Users save links but rarely return to them.  
* Articles contain distracting layouts, advertisements, and unnecessary page elements.  
* Reading on a smartphone can be uncomfortable.  
* Highlights and notes become disconnected from their original sources.  
* Users struggle to find previously saved information.  
* Reading and research workflows are fragmented across different applications.  
* AI tools do not always provide reliable references to the source material.  
* Moving between mobile and desktop interrupts reading and research.

## **1.5 Product positioning**

The product combines four connected capabilities:

1. **Read:** articles, PDFs, reports, and other supported documents.  
2. **Capture:** save web pages and content from mobile applications.  
3. **Organize:** highlights, notes, tags, collections, and projects.  
4. **Understand:** search, summarize, and ask AI questions about saved sources.

The web article workflow should be a core product capability, not a disconnected import utility.

---

# **2\. Product Scope**

## **2.1 Core features**

### **Reading**

* Read web articles in a distraction-free reader.  
* Read supported PDFs, TXT, EPUB  
* Adjust typography, text size, spacing, and theme.  
* Track reading progress.  
* Resume reading from another device.  
* Save highlights and annotations.  
* Add notes to a document or a specific passage.

### **Web capture**

* Share a URL from another application into the mobile app.  
* Save an article using a browser extension or browser integration when available.  
* Paste a URL into the web app.  
* Extract the main readable content from supported web pages.  
* Save the original URL and source metadata.  
* Keep a saved item even if article extraction fails.  
* Process captured articles asynchronously.  
* Retry failed extraction.  
* Detect duplicate URLs where practical.

### **Knowledge management**

* Organize content using collections, folders, tags, and projects.  
* Search across articles, PDFs, notes, and highlights.  
* Filter content by type, tag, source, date, and reading status.  
* Link notes to original documents and exact passages.  
* Export user-created content.

### **AI**

* Summarize supported articles and documents.  
* Ask questions about a single source.  
* Ask questions across selected sources.  
* Generate answers with citations to the source material.  
* Extract key points and concepts.  
* Generate study notes and research summaries.  
* Distinguish source-grounded answers from general model knowledge.

### **Synchronization**

* Sync content metadata, reading progress, highlights, and notes.  
* Maintain a local cache for recently used content.  
* Resolve concurrent edits safely.  
* Support retryable background synchronization.

---

# **3\. Platform Strategy**

## **3.1 Android and iOS applications**

**Technology:** Flutter.

The mobile applications provide:

* Reading and annotation.  
* PDF, TXT, EPUB viewing.  
* Offline access to downloaded content.  
* Sharing articles through the operating system share sheet.  
* Background synchronization.  
* Push notifications where justified.  
* Account and subscription management.  
* AI interactions.

The mobile app should register as a share target for supported text and URL payloads.

When the user selects Share from a browser or another application, the Reading & Research Workspace app should appear in the available destinations.

### **Mobile sharing flow**

1. The user opens an article in a browser.  
2. The user selects Share.  
3. The user selects Reading & Research Workspace.  
4. The app receives the URL and, when provided by the source application, the title or selected text.  
5. The app creates a local capture record immediately.  
6. The user can optionally choose a collection or add a tag.  
7. The URL is sent to the backend when connectivity is available.  
8. The backend retrieves and extracts supported article content.  
9. The saved item becomes available for reading and search.  
10. The result synchronizes with the user's other devices.

The capture interface should not require the user to wait for full article extraction before confirming that the item was saved.

## **3.2 Web application**

**Recommended technology:** React \+ TypeScript.

The web app is a first-class product surface, not merely an administration interface.

### **Core screens**

* Sign in / registration.  
* Home dashboard.  
* Inbox / reading queue.  
* Article reader.  
* PDF reader.  
* Library.  
* Collections and projects.  
* Notes and highlights.  
* Search.  
* AI assistant.  
* Settings and subscription management.

### **Desktop layout**

Use a three-panel layout where appropriate:

* **Left sidebar:** navigation, inbox, library, collections, tags.  
* **Center panel:** article, PDF, notes, or search results.  
* **Right panel:** contextual notes, highlights, metadata, or AI assistant. In the reader this is a sliding drawer, opened by a compact bottom-right note button. Anchor notes to selected text or the visible passage, offer new/edit actions at note checkpoints, and allow saved notes to be copied into multiple writing documents while always retaining the complete source notebook.

The layout should adapt to smaller screens, with collapsible navigation and contextual panels.

### **Web app capabilities**

The web app must allow users to:

* Save a URL by pasting it.  
* Review and process their reading queue.  
* Read extracted articles.  
* Read supported PDFs.  
* Add and edit highlights and notes.  
* Search across their knowledge base.  
* Use AI with selected sources.  
* Manage collections and tags.  
* View source metadata and original URLs.  
* Resume reading from the last synchronized position.  
* Manage account, privacy, exports, and subscription.

### **Responsive design**

The web app must support desktop, tablet, and mobile browser sizes.

However, responsive web behavior is not equivalent to native mobile sharing. The operating system share sheet and background capabilities require dedicated mobile implementation.

## **3.3 Browser capture**

Browser capture should be developed in stages.

### **Stage A — URL capture**

Provide a URL input in the web app.

The user pastes a link, submits it, and receives immediate confirmation that the item has been added to the reading queue.

This is the simplest and most reliable initial implementation.

### **Stage B — Browser extension**

Develop a browser extension for Chromium-based browsers, with architecture that can support other browsers later.

Features:

* Save the current tab.  
* Send the current page URL to the user's account.  
* Optionally send the page title and selected text.  
* Display a confirmation state.  
* Allow choosing a collection or applying a tag.  
* Detect when the user is not authenticated.  
* Avoid collecting browsing history or unrelated page content.

The extension must request only the browser permissions necessary for its explicit capture actions.

### **Stage C — Additional capture integrations**

Evaluate additional browser and platform integrations based on demand.

Do not block the MVP on a full extension ecosystem.

---

# **4\. Web Article Capture and Reading**

## **4.1 Functional requirements**

Each captured article should have:

* Original URL.  
* Canonical URL, when discoverable.  
* Title.  
* Author, when discoverable.  
* Website or publisher name.  
* Publication date, when discoverable.  
* Capture timestamp.  
* Main readable text, when extraction succeeds.  
* Featured image URL, when available and appropriate.  
* Language, when detectable.  
* Reading progress.  
* Reading status.  
* Processing status.  
* Tags and collections.  
* User notes and highlights.

Do not assume that all metadata will be available for every website.

## **4.2 Capture states**

Each captured item should have an explicit state:

* `queued`: saved and awaiting processing.  
* `processing`: extraction is running.  
* `ready`: readable content is available.  
* `partial`: some metadata or content was recovered.  
* `failed`: processing failed.  
* `unsupported`: the source cannot currently be processed.  
* `archived`: removed from the active reading queue.

Capture status and reading status should be separate.

For example, an article can be `ready` for reading but still be `unread`.

## **4.3 Article extraction pipeline**

Recommended processing flow:

1. Validate the submitted URL.  
2. Normalize the URL and remove tracking parameters where safe.  
3. Check whether a matching capture already exists for the user.  
4. Create or update the capture record.  
5. Enqueue extraction in a background job.  
6. Fetch the page under controlled network and resource limits.  
7. Parse metadata.  
8. Extract the main readable text.  
9. Remove navigation, advertising, and other non-essential page elements where possible.  
10. Store the extracted representation and extraction metadata.  
11. Mark the item as ready, partial, unsupported, or failed.  
12. Notify clients through polling or another synchronization mechanism.  
13. Make the content searchable after processing succeeds.

Use a mature article extraction library or service after validating its licensing, reliability, and maintenance status.

Do not build a general-purpose HTML parsing engine from scratch unless required.

## **4.4 Reader behavior**

The article reader should:

* Display a clean, readable version of the article.  
* Preserve headings, paragraphs, lists, quotations, and links where possible.  
* Provide configurable font size, line spacing, and reading theme.  
* Support highlights and notes.  
* Display the original source URL.  
* Save reading progress.  
* Allow opening the original page in the system browser.  
* Offer a retry or fallback action when extraction is incomplete.

Do not attempt to reproduce the full original website layout. The reader's purpose is to provide a clean reading experience.

## **4.5 Handling extraction failures**

If extraction fails:

* Keep the saved URL in the user's library.  
* Show the original title and URL when available.  
* Explain that readable content could not be retrieved.  
* Offer to retry processing.  
* Allow opening the original website.  
* Preserve user-created notes and metadata.  
* Avoid silently deleting the capture.

Possible causes include authentication requirements, paywalls, bot protection, dynamic content, invalid URLs, or network failures.

Do not attempt to bypass paywalls, authentication, or technical access controls.

## **4.6 Copyright and content handling**

* Store only the content necessary for the product's supported reading experience.  
* Respect applicable website terms and access restrictions.  
* Do not republish captured articles publicly by default.  
* Treat captured content as private user data.  
* Store source attribution and original URLs.  
* Provide a deletion workflow.  
* Review copyright implications before launching large-scale server-side extraction.  
* Do not assume that a publicly accessible page grants unrestricted rights to redistribute its full text.

The product should focus on private reading, annotation, and personal research.

---

# **5\. Information Architecture**

## **5.1 Main navigation**

### **Mobile navigation**

Recommended bottom navigation:

1. Home  
2. Inbox  
3. Search  
4. AI  
5. Library

The Notes feature should be accessible contextually from articles, PDFs, and the library. A dedicated Notes destination may be added if user testing demonstrates sufficient demand.

### **Web navigation**

Recommended sidebar:

* Home  
* Inbox  
* All items  
* Highlights  
* Notes  
* Collections  
* Tags  
* Search  
* AI assistant  
* Settings

The navigation should remain consistent across platforms while adapting to their interaction patterns.

## **5.2 Home dashboard**

The dashboard should show:

* Continue reading.  
* Recently saved items.  
* Items awaiting processing.  
* Unread items.  
* Recent notes and highlights.  
* Recently used collections.  
* Optional research suggestions.

Do not make the dashboard overly complex in the MVP.

## **5.3 Inbox**

The Inbox is the central destination for newly captured content.

Features:

* List and grid views where appropriate.  
* Unread / reading / completed filters.  
* Processing status.  
* Sort by capture date, publication date, or title.  
* Quick archive.  
* Quick tag and collection assignment.  
* Bulk actions on the web app.  
* Retry extraction.  
* Open original source.

The Inbox must make it easy to distinguish newly saved articles from content already processed or read.

## **5.4 Library**

The Library contains all saved content, regardless of reading status.

Supported item types:

* Web article.  
* PDF.  
* Text document, when supported.  
* Note.  
* Highlight or excerpt.  
* Other explicitly supported content types.

Do not represent an unsupported document type as fully readable. Display its metadata and available actions accurately.

## **5.5 Search**

Search should cover:

* Article titles.  
* Extracted article text.  
* PDF text.  
* Notes.  
* Highlights.  
* Tags.  
* Collection names.

Use PostgreSQL full-text search for the initial server-side implementation and SQLite FTS for local search.

Semantic search and vector retrieval may be introduced after the basic search experience is reliable.

---

# **6\. Core User Flows**

## **6.1 Save an article from mobile**

1. User opens a web page.  
2. User selects Share.  
3. User chooses Reading & Research Workspace.  
4. The app receives the URL.  
5. The app creates a local capture record.  
6. The user sees immediate confirmation.  
7. The item is synchronized when online.  
8. The backend extracts the article.  
9. The item appears in the Inbox.  
10. The user can read, highlight, annotate, and ask AI questions.

Acceptance criteria:

* A capture should be acknowledged without waiting for extraction.  
* A capture created offline should remain queued locally.  
* A failed extraction must not remove the saved URL.  
* Duplicate captures should be handled consistently.  
* The source URL must remain accessible.

## **6.2 Save an article from the web app**

1. User opens the web app.  
2. User selects Add URL.  
3. User pastes a URL.  
4. User optionally chooses a collection or tags.  
5. The web app submits the request.  
6. The backend creates the capture record.  
7. The item appears immediately in the Inbox.  
8. The frontend updates the processing state.

## **6.3 Read and annotate**

1. User opens an article or PDF.  
2. The reader loads the available content.  
3. User selects a passage.  
4. User creates a highlight.  
5. User optionally attaches a note.  
6. The highlight is linked to the source and passage.  
7. The change is saved locally or remotely.  
8. The change is synchronized across devices.

## **6.4 Ask AI about an article**

1. User opens an article or PDF.  
2. User opens the contextual AI panel.  
3. User submits a question.  
4. The backend retrieves relevant source passages.  
5. The AI generates an answer grounded in those passages.  
6. The answer includes citations to the source.  
7. The user can open the cited passage.  
8. The interaction may be saved in the source's conversation history.

## **6.5 Continue reading across devices**

1. User reads an article on mobile.  
2. Reading progress is saved.  
3. User opens the same article in the web app.  
4. The web app retrieves the latest synchronized progress.  
5. The reader resumes at the appropriate location.

When multiple devices update progress concurrently, use a documented conflict policy rather than silently overwriting user data.

---

# **7\. Technical Architecture**

## **7.1 High-level architecture**

The product consists of:

* Flutter mobile application.  
* React web application.  
* Optional browser extension.  
* FastAPI REST API.
* PostgreSQL database.  
* SQLite local database on mobile.  
* Object storage for supported files and derived artifacts.  
* Background job queue for article extraction, indexing, and AI tasks.  
* AI provider integration.  
* Search and retrieval services.

## **7.2 Mobile application**

**Stack:** Flutter \+ SQLite.

Responsibilities:

* UI and navigation.  
* Article and PDF reading.  
* Native share-target integration.  
* Local persistence.  
* Offline access to selected content.  
* Local search.  
* Highlight and note creation.  
* API communication.  
* Authentication and token management.  
* Synchronization and retry handling.

The mobile app should separate UI, domain logic, persistence, and remote API layers.

## **7.3 Web frontend**

**Stack:** React \+ TypeScript.

Responsibilities:

* Responsive UI.  
* Authentication.  
* Library and Inbox management.  
* Article and PDF reading.  
* Notes and highlights.  
* Search and filtering.  
* AI assistant interface.  
* Subscription and account settings.  
* Capture by URL.  
* Synchronization with backend state.

Use a maintainable component system and consistent API client.

The web app should not directly access the production database.

## **7.4 Backend**

**Stack:** Python FastAPI API.

Responsibilities:

* Authentication and authorization.  
* User and subscription management.  
* Capture creation and status tracking.  
* Article extraction jobs.  
* Content metadata and storage.  
* Notes, highlights, collections, and tags.  
* Search.  
* AI orchestration.  
* Retrieval and citation generation.  
* Rate limiting and usage accounting.  
* Data export and deletion.  
* Synchronization endpoints.

## **7.5 Database**

**Server:** PostgreSQL.

Use PostgreSQL for authoritative account and content data, relationships, search metadata, and server-side synchronization.

**Local mobile database:** SQLite.

Use SQLite for local item metadata, cached article content, reading progress, notes, highlights, pending operations, and offline state.

## **7.6 Background processing**

Use FastAPI queues for tasks that should not block API requests:

* URL extraction.  
* Metadata enrichment.  
* Document text extraction.  
* Content indexing.  
* Embedding generation, if enabled.  
* AI summarization.  
* Bulk imports.  
* Data export.

Background jobs must be retryable, observable, idempotent where possible, and subject to execution limits.

---

# **8\. Data Model**

The schema below is a conceptual starting point. The implementation should use FastAPI migrations and explicit relationships, indexes, and foreign-key constraints.

## **8.1 users**

* id  
* name  
* email  
* password\_hash / authentication provider fields  
* locale  
* created\_at  
* updated\_at  
* deleted\_at

## **8.2 documents**

Represents a saved content item, including articles and PDFs.

* id  
* user\_id  
* type  
* title  
* canonical\_url  
* original\_url  
* author  
* publisher  
* published\_at  
* captured\_at  
* language  
* mime\_type  
* file\_storage\_key, nullable  
* extracted\_text, nullable  
* extraction\_status  
* extraction\_error\_code, nullable  
* extraction\_completed\_at, nullable  
* content\_hash, nullable  
* metadata\_json  
* created\_at  
* updated\_at  
* deleted\_at

Important constraints:

* `user_id` must be checked for every access.  
* `type` must use a defined set of values.  
* `extraction_status` must use a defined state machine.  
* Do not assume `canonical_url` is always available.  
* Avoid storing secrets or sensitive tokens in `metadata_json`.

## **8.3 document\_contents**

Optional separate table for larger or versioned extracted content.

* id  
* document\_id  
* version  
* content\_format  
* extracted\_text  
* content\_hash  
* created\_at

Use this table if content versioning, large payloads, or re-extraction history justify the added complexity.

## **8.4 reading\_progress**

* id  
* user\_id  
* document\_id  
* progress\_value  
* position\_data\_json  
* last\_read\_at  
* updated\_at

For articles, progress may be represented as a normalized position or passage identifier. For PDFs, it may include the page number and an optional viewport position.

## **8.5 highlights**

* id  
* user\_id  
* document\_id  
* selected\_text  
* locator\_json  
* color  
* note\_text, nullable  
* created\_at  
* updated\_at  
* deleted\_at

The locator should preserve enough information to reconnect a highlight to its source.

For articles, use a robust text or DOM-based locator where feasible. For PDFs, store page and selection coordinates or a suitable PDF text locator.

## **8.6 notes**

* id  
* user\_id  
* document\_id, nullable  
* highlight\_id, nullable  
* title, nullable  
* body  
* created\_at  
* updated\_at  
* deleted\_at

Notes may be standalone or linked to a document or highlight.

## **8.7 collections**

* id  
* user\_id  
* name  
* description, nullable  
* created\_at  
* updated\_at

## **8.8 document\_collections**

* document\_id  
* collection\_id  
* created\_at

## **8.9 tags**

* id  
* user\_id  
* name  
* created\_at

## **8.10 document\_tags**

* document\_id  
* tag\_id

## **8.11 ai\_conversations**

* id  
* user\_id  
* title  
* scope\_type  
* scope\_id, nullable  
* created\_at  
* updated\_at

## **8.12 ai\_messages**

* id  
* conversation\_id  
* role  
* content  
* model\_identifier, nullable  
* token\_usage\_json, nullable  
* created\_at

## **8.13 ai\_citations**

* id  
* message\_id  
* document\_id  
* source\_locator\_json  
* quoted\_text, nullable  
* created\_at

## **8.14 sync\_operations**

Use a synchronization mechanism that supports reliable retry and conflict handling.

Possible fields:

* id  
* user\_id  
* client\_operation\_id  
* entity\_type  
* entity\_id  
* operation\_type  
* payload\_json  
* status  
* created\_at  
* processed\_at, nullable

The exact implementation may use an operation log, version fields, timestamps, or a combination. Document the chosen strategy before building offline synchronization.

## **8.15 capture\_jobs**

* id  
* user\_id  
* document\_id  
* submitted\_url  
* status  
* attempt\_count  
* error\_code, nullable  
* started\_at, nullable  
* completed\_at, nullable  
* created\_at  
* updated\_at

This may be combined with a general job tracking system if the implementation can still expose reliable capture status to clients.

---

# **9\. API Design**

All API routes should be versioned, for example under `/api/v1`.

Every user-specific resource must enforce authorization at the backend.

## **9.1 Authentication**

* `POST /api/v1/auth/register`  
* `POST /api/v1/auth/login`  
* `POST /api/v1/auth/logout`  
* `GET /api/v1/me`  
* `PATCH /api/v1/me`

Use a suitable FastAPI authentication strategy for first-party mobile and web clients. Token storage and session handling must follow the security model for each platform.

## **9.2 Documents and library**

* `GET /api/v1/documents`  
* `POST /api/v1/documents`  
* `GET /api/v1/documents/{id}`  
* `PATCH /api/v1/documents/{id}`  
* `DELETE /api/v1/documents/{id}`  
* `POST /api/v1/documents/{id}/archive`  
* `POST /api/v1/documents/{id}/retry-extraction`

## **9.3 Web capture**

* `POST /api/v1/captures`  
* `GET /api/v1/captures/{id}`  
* `GET /api/v1/captures/{id}/status`

Example request:

{  
  "url": "https\://example.com/article",  
  "title": "Optional title supplied by the client",  
  "collection\_ids": \[\],  
  "tags": \[\]  
}

Example response:

{  
  "id": "document-id",  
  "type": "web\_article",  
  "original\_url": "https\://example.com/article",  
  "title": "Optional title supplied by the client",  
  "extraction\_status": "queued",  
  "created\_at": "2026-01-01T12:00:00Z"  
}

The examples are illustrative. The actual implementation should define ID formats, validation errors, timestamp formats, and response envelopes consistently.

The capture endpoint should return promptly after creating a durable record and scheduling extraction.

## **9.4 Reading progress**

* `GET /api/v1/documents/{id}/progress`  
* `PUT /api/v1/documents/{id}/progress`

## **9.5 Highlights and notes**

* `GET /api/v1/documents/{id}/highlights`  
* `POST /api/v1/documents/{id}/highlights`  
* `PATCH /api/v1/highlights/{id}`  
* `DELETE /api/v1/highlights/{id}`  
* `GET /api/v1/notes`  
* `POST /api/v1/notes`  
* `PATCH /api/v1/notes/{id}`  
* `DELETE /api/v1/notes/{id}`

## **9.6 Collections and tags**

* `GET /api/v1/collections`  
* `POST /api/v1/collections`  
* `PATCH /api/v1/collections/{id}`  
* `DELETE /api/v1/collections/{id}`  
* `GET /api/v1/tags`  
* `POST /api/v1/tags`

## **9.7 Search**

* `GET /api/v1/search?q=...`  
* `POST /api/v1/search`

Search filters may include:

* Content type.  
* Collection.  
* Tag.  
* Reading status.  
* Capture date.  
* Source domain.

## **9.8 AI**

* `POST /api/v1/ai/summarize`  
* `POST /api/v1/ai/ask`  
* `POST /api/v1/ai/conversations`  
* `GET /api/v1/ai/conversations/{id}`  
* `POST /api/v1/ai/conversations/{id}/messages`

AI endpoints must enforce subscription limits, per-user usage quotas, and document-access permissions.

## **9.9 Synchronization**

* `GET /api/v1/sync/changes`  
* `POST /api/v1/sync/operations`

The implementation must define cursors, versioning, deletion tombstones, conflict resolution, and idempotency.

---

# **10\. Search and AI Architecture**

## **10.1 Initial search**

Start with PostgreSQL full-text search for server-side search and SQLite FTS for local search.

Search should include:

* Document titles.  
* Extracted article text.  
* PDF text.  
* Notes.  
* Highlights.

Add indexes based on measured query patterns.

## **10.2 Retrieval-augmented generation**

AI should use retrieval-augmented generation (RAG) when answering questions about a user's saved content.

Recommended pipeline:

1. Authenticate the user.  
2. Verify access to the selected documents.  
3. Retrieve relevant source passages.  
4. Assemble a context with document identifiers and locators.  
5. Send the context to the AI provider.  
6. Generate an answer grounded in the retrieved passages.  
7. Store citations and usage metadata.  
8. Return the answer with links to the relevant source passages.

Vector search can be introduced using PostgreSQL with a vector extension or a dedicated service if the scale and quality requirements justify it.

Do not require a vector database for the first release if conventional search and limited retrieval are sufficient.

## **10.3 Citation requirements**

AI answers about saved content should:

* Identify the source document.  
* Link to the relevant article or PDF.  
* Reference a specific passage where possible.  
* Avoid inventing citations.  
* Indicate when available source material does not answer the question.  
* Distinguish retrieved source evidence from general explanations when both are used.

## **10.4 Article summaries**

A summary should be stored as derived content, not as a replacement for the source.

Store relevant metadata, such as:

* Source document ID.  
* Summary type.  
* Model identifier.  
* Generation timestamp.  
* Language.  
* Usage metadata.

Regenerate summaries when the source changes materially or when the user requests it.

---

# **11\. Synchronization and Offline Support**

## **11.1 Local-first principles**

The mobile app should remain useful when offline.

Locally available data may include:

* Document metadata.  
* Downloaded article text.  
* Selected PDF files.  
* Reading progress.  
* Notes.  
* Highlights.  
* Collections and tags.  
* Pending capture and edit operations.

The server remains authoritative for account state, subscriptions, cross-device synchronization, and server-side processing.

## **11.2 Pending operations**

When offline, the client should store pending operations locally.

Examples:

* Save a URL.  
* Update reading progress.  
* Create a note.  
* Create a highlight.  
* Update a collection.  
* Archive a document.

Operations should be retried safely after connectivity returns.

## **11.3 Conflict resolution**

Define conflict rules per entity.

Recommended starting points:

* Use server-issued versions or update timestamps.  
* Treat client operation IDs as idempotency keys.  
* Avoid losing note content during concurrent edits.  
* Resolve simple reading-progress conflicts using a documented policy.  
* Preserve deletion tombstones long enough for offline devices to synchronize.  
* Surface unresolved conflicts instead of silently discarding edits.

## **11.4 Cross-platform consistency**

The web app and mobile apps must use the same canonical backend records.

Reading progress and annotation locators should use platform-independent representations wherever possible.

---

# **12\. Security, Privacy, and Compliance**

## **12.1 Authentication and authorization**

* Enforce authentication on private resources.  
* Enforce ownership checks for every document, note, highlight, collection, and AI conversation.  
* Apply rate limits to capture and AI endpoints.  
* Use secure transport.  
* Store credentials and tokens securely.  
* Avoid exposing server secrets in mobile or web clients.

## **12.2 URL capture security**

The capture pipeline accepts user-supplied URLs and therefore introduces server-side request forgery (SSRF) risks.

The implementation must:

* Allow only supported URL schemes, normally HTTP and HTTPS.  
* Block loopback, private, link-local, and internal network addresses.  
* Revalidate DNS results and redirect destinations.  
* Apply limits to redirects, response sizes, execution time, and downloaded resources.  
* Avoid accessing cloud metadata endpoints or internal services.  
* Prevent unsafe file or protocol handling.  
* Avoid executing arbitrary page scripts in the extraction environment.  
* Log security-relevant failures without exposing secrets.

This is a release-blocking security requirement.

## **12.3 Privacy**

* Collect only necessary personal data.  
* Explain how saved content and AI requests are processed.  
* Provide account deletion and data export.  
* Define retention policies for logs and derived content.  
* Avoid sending content to an AI provider without an appropriate product disclosure.  
* Provide controls for AI features where feasible.  
* Review applicable privacy and data-protection requirements before launch.

## **12.4 Captured content isolation**

* Treat imported HTML and extracted text as untrusted input.  
* Sanitize rendered content.  
* Do not execute captured scripts.  
* Prevent cross-site scripting in the web reader.  
* Avoid rendering unsafe embedded resources.  
* Ensure one user can never access another user's saved content.

## **12.5: Usage Metrics and Telemetry (Usage Tracking)** 

To monitor app adoption and usage without compromising privacy, the system will exclusively collect aggregated and anonymized usage data, tracking the following key events:

* **Capture metrics:** Count of successfully saved URLs, extraction failure rates, and distribution by source platform (mobile share sheet, web app, extension).  
* **Reading and engagement metrics:** Reading sessions started, completed, and average reading progress per document.  
* **Feature metrics:** Use of highlights, notes created, searches performed, and AI queries executed (including tokens consumed per user).  
* **Collection policy:** Telemetry data will never contain full texts of documents, article titles, or content of users' private notes/chats. Each event will be associated with an anonymous or pseudonymized user ID.

## **Section 12.6: Server-Side Privacy and Security**

Approved implementation decision (2026-10-14): P0 uses server-side encryption and processing, strict user isolation, PostgreSQL row-level security, no administrator content-viewing interface, restricted audited operational access, and content-free logs. The service does not claim end-to-end encryption or zero operator access. Authorized server processes handle readable content for extraction, search, and AI. Production infrastructure must encrypt storage, backups, and transport and manage keys separately. AI requires user consent and appropriate provider retention and training terms. See `docs/decisions/001-privacy-architecture.md`.

---

# **13\. Monetization**

## **13.1 Freemium**

The initial business model is freemium.

The free tier should let users understand the core value of capture, reading, and organization before requiring payment.

Potential free features:

* Save articles.  
* Read saved content.  
* Basic notes and highlights.  
* Basic search.  
* Limited synchronization or storage if necessary.

Potential premium features:

* Higher AI usage limits.  
* AI questions across multiple documents.  
* Advanced summaries.  
* Advanced research workflows.  
* Expanded storage or document processing.  
* Additional export and organization capabilities, if justified by costs.

Do not impose arbitrary restrictions on essential data access that could undermine user trust.

## **13.2 Illustrative pricing hypotheses**

These are hypotheses to validate, not final prices.

* **Free:** €0.  
* **Plus:** €7.99/month or €59.99/year.  
* **Pro:** €12.99/month or €99.99/year.

Start with one paid tier unless research shows a clear need for multiple tiers.

## **13.3 Cost controls**

AI usage should be metered and limited.

Track:

* AI requests per user.  
* Tokens consumed.  
* Average AI cost per active user.  
* Extraction cost per captured article.  
* Storage and bandwidth per user.  
* Premium conversion.  
* Subscription churn.

The product must avoid unlimited AI commitments before the unit economics are understood.

---

# **14\. Analytics and Product Metrics**

Track product events without collecting unnecessary personal content.

Suggested events:

* `account_created`  
* `onboarding_completed`  
* `article_capture_started`  
* `article_capture_succeeded`  
* `article_capture_failed`  
* `article_opened`  
* `article_reading_completed`  
* `highlight_created`  
* `note_created`  
* `search_performed`  
* `ai_question_submitted`  
* `ai_answer_received`  
* `subscription_started`  
* `subscription_cancelled`

## **Core metrics**

### **Activation**

Percentage of new users who save an article or document and subsequently open or annotate it.

### **Capture success**

Percentage of capture requests that produce a usable reading item.

### **Reading engagement**

Number of reading sessions, return visits, and completed reading items.

### **Retention**

D7 and D30 retention.

### **Cross-platform adoption**

Percentage of active users who use more than one platform.

### **AI engagement**

AI adoption and repeat usage among eligible users.

### **Monetization**

Paid conversion, churn, revenue per paying user, and AI cost per active user.

### **Capture reliability**

Capture latency, extraction failure rate, and retry success rate.

---

# **15\. MVP Scope and Priorities**

## **P0 — Essential MVP**

* Registration and login.  
* Flutter mobile app for Android and iOS.  
* Responsive web app.  
* Article capture by pasted URL in the web app.  
* Mobile share-target integration.  
* Background article extraction.  
* Inbox and library.  
* Distraction-free article reader.  
* Basic PDF reading.  
* Highlights and notes.  
* Collections and tags.  
* Basic search.  
* Local SQLite storage for mobile.  
* Python FastAPI API and PostgreSQL.
* Basic synchronization.  
* AI summaries and source-grounded questions for supported documents.  
* Source citations in AI answers.  
* Account deletion and basic export.  
* Basic monitoring and usage limits.  
* Secure URL-fetching pipeline.

## **P1 — Near-term improvements**

* Browser extension.  
* Improved PDF annotations.  
* Cross-device reading progress.  
* Search across notes and highlights.  
* Advanced collection management.  
* Better extraction retries and diagnostics.  
* AI questions across multiple documents.  
* Semantic retrieval where justified.  
* Bulk operations on the web app.  
* Import from supported external formats.  
* More complete offline support.

## **P2 — Future possibilities**

* Shared collections.  
* Team research spaces.  
* Collaborative annotations.  
* Advanced citation and bibliography export.  
* Automated research workflows.  
* Additional browser integrations.  
* Additional import and export formats.  
* Advanced knowledge graph features.  
* Integrations with external note-taking systems.

P2 features must not delay validation of the core capture–read–annotate–retrieve workflow.

---

# **16\. Recommended Development Roadmap**

A realistic initial plan is approximately 10–12 weeks for a focused team using AI-assisted development, subject to team size, experience, and the complexity of PDF annotation and extraction.

## **Phase 1 — Foundation**

* Repository and project setup.  
* Authentication.  
* Python FastAPI API.
* PostgreSQL schema.  
* Mobile app foundation.  
* Web app foundation.  
* Shared API contracts.

**Deliverable:** Users can sign in to mobile and web clients.

## **Phase 2 — Capture pipeline**

* URL submission.  
* Capture record creation.  
* Background jobs.  
* Article metadata extraction.  
* Main-content extraction.  
* Capture status.  
* SSRF and resource-limit protections.

**Deliverable:** A user can submit a URL and receive a saved, processable item.

## **Phase 3 — Reading experience**

* Inbox.  
* Article reader.  
* PDF reader.  
* Reading progress.  
* Basic collections and tags.  
* Mobile share target.  
* Web app URL capture.

**Deliverable:** Users can capture and read content across platforms.

## **Phase 4 — Notes and search**

* Highlights.  
* Notes.  
* Source locators.  
* Basic search.  
* SQLite persistence.  
* Initial synchronization.  
* Offline pending operations.

**Deliverable:** Users can preserve and retrieve information.

## **Phase 5 — AI**

* Summaries.  
* Document questions.  
* Retrieval.  
* Citation handling.  
* Usage accounting.  
* Rate limits.

**Deliverable:** Users can query supported saved sources with traceable answers.

## **Phase 6 — Stabilization and launch**

* Automated tests.  
* Security review.  
* Privacy and deletion flows.  
* Monitoring.  
* Subscription integration.  
* Store assets and release preparation.  
* Closed testing.  
* User feedback and bug fixes.

**Deliverable:** A release candidate for controlled public testing.

## **Browser extension scheduling**

The browser extension can be developed alongside the later capture and reading phases, or immediately after the first functional web capture flow. It should not block the initial release if URL capture and mobile sharing already work reliably.

---

# **17\. Testing Strategy**

## **Unit tests**

* URL validation and normalization.  
* Capture state transitions.  
* Article metadata parsing.  
* Reading progress calculations.  
* Highlight locator serialization.  
* Synchronization conflict rules.  
* Subscription and usage limits.

## **Integration tests**

* Create capture and schedule extraction.  
* Successful and failed article extraction.  
* Duplicate capture handling.  
* Note and highlight persistence.  
* Search indexing.  
* AI answer and citation creation.  
* Cross-device updates.  
* Account deletion.

## **End-to-end tests**

* Save URL in the web app and open it on mobile.  
* Share an article from a mobile browser.  
* Read and annotate an article.  
* Continue reading on another device.  
* Ask AI a question and open its cited passage.  
* Retry a failed capture.  
* Use the app offline and synchronize later.

## **Security tests**

* SSRF and redirect validation.  
* Private-resource access prevention.  
* Authorization and tenant isolation.  
* XSS through imported article content.  
* Malformed URLs and oversized responses.  
* Rate limiting.  
* Token and session handling.

## **Acceptance criteria**

The MVP is ready for controlled release when:

* Users can save an article from mobile sharing or web URL submission.  
* Capture confirmation does not depend on extraction completing.  
* Extraction failures preserve the original URL.  
* Saved content can be read and annotated.  
* Notes and highlights remain linked to their sources.  
* Supported content can be searched.  
* AI answers include valid source references.  
* Mobile and web clients synchronize the core user data.  
* Private resources are protected by backend authorization.  
* URL extraction passes the required security checks.  
* Users can delete their account and access their export options.

---

# **18\. Implementation Instructions for AI Agents**

## **18.1 General rules**

* Read the existing repository before making changes.  
* Do not assume a new application needs to be generated from scratch.  
* Follow existing conventions where they are sound.  
* Keep mobile, web, and backend responsibilities separated.  
* Implement database migrations for schema changes.  
* Write tests for core domain logic and API behavior.  
* Never hardcode production credentials or API secrets.  
* Never bypass authentication or authorization for convenience.  
* Do not mark a feature as complete without verifying its acceptance criteria.  
* Update API documentation when changing contracts.  
* Keep the README and environment configuration examples current.

## **18.2 Suggested repository structure**

The exact structure should match the existing project. A possible organization is:

reading-research-workspace/  
├── apps/  
│   ├── mobile/             \# Flutter  
│   ├── web/                \# React \+ TypeScript  
│   └── browser-extension/  \# Optional later phase  
├── backend/                \# Python FastAPI API
├── docs/  
│   ├── design\_doc.md  
│   ├── api.md  
│   └── architecture.md  
└── README.md

This structure is a recommendation, not a requirement to reorganize an existing repository.

## **18.3 Implementation sequence**

For each feature:

1. Define its user story.  
2. Define data contracts and validation rules.  
3. Implement backend persistence and authorization.  
4. Implement domain logic.  
5. Add automated tests.  
6. Implement mobile UI and behavior.  
7. Implement web UI and behavior.  
8. Add loading, empty, error, and retry states.  
9. Verify cross-platform consistency.  
10. Update documentation.

## **18.4 Required deliverables**

* Working mobile application.  
* Working responsive web application.  
* Python FastAPI API.
* PostgreSQL migrations.  
* SQLite local persistence.  
* Article capture and extraction pipeline.  
* Automated tests.  
* API documentation.  
* Environment setup instructions.  
* Deployment and backup instructions.  
* Privacy, export, and deletion workflows.  
* Release checklist.

## **18.5 Definition of done**

A feature is complete only when:

* Its behavior matches the specification.  
* Its error states are handled.  
* Its data is validated.  
* Access controls are enforced.  
* Relevant tests pass.  
* It works on supported platforms.  
* It does not silently lose user content.  
* Its implementation and setup are documented.

---

# **19\. Key Product Decisions**

1. The product is a cross-platform reading and research workspace, not only an AI chat application.  
2. The mobile share sheet is a core capture entry point.  
3. URL submission in the web app provides the first browser-independent capture mechanism.  
4. A browser extension is a valuable follow-up, but not a launch blocker.  
5. Article capture must acknowledge the save before extraction finishes.  
6. Original URLs and source attribution must be preserved.  
7. Failed extraction must not destroy the saved item.  
8. Article text, annotations, and AI outputs must remain distinguishable.  
9. Mobile and web clients share a canonical backend data model.  
10. Offline functionality is important, but its scope must be explicit.  
11. AI answers about saved content require source-grounded retrieval and citations.  
12. Security protections for server-side URL fetching are mandatory.  
13. Monetization should begin with a simple freemium model and measured AI limits.  
14. The MVP should validate the complete workflow before adding collaboration and advanced knowledge management.

---

# **20\. Product Success Definition**

The product succeeds when users repeatedly capture useful content, return to read it, preserve meaningful notes, and can later retrieve information without remembering which application or website originally contained it.

The central product loop is:

**Capture → Read → Highlight → Organize → Retrieve → Understand**

Every major feature should strengthen this loop. The web app and browser/mobile capture integrations exist to make it easier to enter the workflow from any device; synchronization ensures that the user's work remains available wherever they continue.



## Approved interaction update — 2026-10-15

This update supersedes earlier standalone-note and Inbox UI descriptions. Reselecting the exact highlighted range toggles it off. New notes begin at selected source passages and retain quotation, exact Unicode locator and source reference; Documents automatically groups them into a source notebook. Users can create empty writing documents and copy source notes into any number of drafts, then edit the complete article as plain text while preserving reference snapshots outside the body. Existing standalone notes remain accessible; no originals or annotations are discarded. Inbox is removed from both clients, and capture opens the library. See `docs/features/annotations.md` and `docs/decisions/004-source-notebooks-and-drafts.md`. Local-free/cloud-subscription boundaries and migration acknowledgement rules remain in force.

## Reader editing update — 2026-10-16

The note drawer and writing documents now provide a toolbar for bold, italic, strike, inline code, headings, bullet/numbered lists and quotations, plus Preview/Write switching. Store the supported Markdown subset in the existing body string so copies, source notebooks, SQLite, sync, migration and exports preserve formatting without changing source locators or rewriting historical data. This supersedes the plain-text-only editor limitation above; editing exposes Markdown markers rather than a WYSIWYG surface. See `docs/decisions/006-portable-note-formatting.md` for the contract and limitations.

## Note workflow corrections — 2026-10-16

The editor now renders formatting directly while writing, superseding the marker-visible Write/Preview workflow. The floating button starts a new contextual note after a save; existing annotations require explicit Edit. In the same flow, save-and-add can select an existing writing document or create one, retaining it for retry after an append error. Source notebooks contain note bodies only, each with a direct passage action; stored quotations/provenance remain intact. See `docs/decisions/007-visual-note-editing-and-navigation.md`.


## Shared note editing update — 2026-10-16

Consolidated source notebooks keep their note dropdown. Edit changes only the note content; note editors have no document-title/reassignment fields. Writing-document attachments now refer to one canonical note by stable UUID and display its latest body across every attachment. A document-specific variant requires Duplicate for this document, creating a fresh note identity and replacing only that attachment. Provenance, source files and locators are preserved. Existing copies are adopted only on unique provenance/body matches; ambiguous historical snapshots remain recoverable and labelled. Authored prose remains separate from live note bodies. See docs/features/annotations.md and decision 011 for contracts, migration, validation and limitations.


Source-notebook and writing-document note displays/editors show only note content plus See reference. New attachments store the shared-note key and source anchor/link, not a copied original quotation. Exact source quotations stay on canonical notes for validation and are revealed only on request; existing files, annotations and historical quotation snapshots are preserved.
