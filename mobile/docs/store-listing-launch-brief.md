# Reading Workspace — store listing & launch brief

**Prepared:** 11 November 2026  
**Product scope:** the standalone `mobile/` app only. It is an anonymous, local-first reader and writing workspace; it is not the subscription-gated web/cloud product.

This is the hand-off document for the agent/person who will create the launch strategy, configure the App Store/Play Console listings, and produce the final device captures. It is deliberately precise about what may be claimed. Do not turn an unverified native behaviour into a marketing claim.

## 1. Product truth, positioning and boundaries

### One-sentence positioning

**Reading Workspace is a private, offline-first place to read your own documents, save notes and keep a personal library on your phone.**

### What the released mobile app does

- Reads local PDF, EPUB, DRM-free legacy MOBI and TXT files; preserves the originals.
- Saves an article from its original URL for offline reading (the device connects to that site only when the user requests the capture).
- Lets people highlight passages, make linked notes, create standalone writing documents, organize sources/notes, search locally, and export documents/workspace backups.
- Offers visual reader settings, scrolling/page/speed/guided reading modes, and optional downloadable offline reading voices (Italian, English, Spanish and Catalan). Voice installation is user initiated; reading stays on device after installation.
- Supports local voice dictation for notes, subject to OS capability and permission; recordings are not retained by app code.
- Is available in English, Italian, Spanish and Catalan.

### Claims to use exactly / claims to avoid

| Safe claim | Do not claim |
| --- | --- |
| “No account required.” | “End-to-end encrypted” / “zero-access encrypted.” |
| “Your library and notes stay on your device.” | “Cannot access the internet”: URL capture contacts the original website when requested and optional voice packs download when requested. |
| “No telemetry, AI or subscription required in the mobile app.” | “No data is ever transmitted” or a privacy guarantee broader than the implementation. |
| “Optional offline reading voices.” | “All speech/voice functions work offline on every device”: availability depends on installed OS/voice assets. |
| “Read PDF, EPUB, TXT and DRM-free legacy MOBI.” | “Supports all ebooks/MOBI/PDFs”: DRM/KF8-only/HUFF-CDIC MOBI and scanned/non-extractable PDFs have limits. |

SQLite is app-private and benefits from the device/platform protections; it is **not SQLCipher encryption**. Native store acceptance, device-specific speech and share-extension behaviour require final device validation.

### Audience hypotheses for the launch owner to validate

1. Privacy-minded readers who annotate long-form articles and personal documents.
2. Students/researchers who want reading notes beside the source without an account.
3. Writers who collect sources and turn notes into exportable drafts.
4. Readers who value Italian, Spanish or Catalan interface/voice availability.

Primary category recommendation: **Productivity**. Secondary choice to evaluate in store consoles: **Books**. Position as a *personal reading workspace*, not a generic ebook store (it does not sell books or provide a content catalogue).

## 2. Store-ready localized metadata

The app name is intentionally unchanged: **Reading Workspace** (17 characters, within Apple/Google Play’s 30-character limit). Keep the title identical across the four locales to protect brand recall.

Apple permits localized name/subtitle, promotional text, description and keywords; Google Play supports localized name, short description and full description. Current official limits: Apple name/subtitle 30 characters, promotional text 170, keywords 100 bytes and description 4,000 characters; Google Play name 30, short description 80 and full description 4,000. Confirm counters in the current consoles before submit. Apple requires at least one screenshot and accepts up to 10; Google asks that screenshots containing text be localized. [Apple metadata reference](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information), [Apple screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications), [Google Play listing help](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en), [Google metadata guidance](https://support.google.com/googleplay/android-developer/answer/13393723?hl=en).

### Italian (`it-IT`)

| Field | Copy |
| --- | --- |
| App name | Reading Workspace |
| App Store subtitle | Leggi, annota, conserva |
| Google Play short description | Leggi i tuoi documenti, annota e conserva note e fonti sul tuo dispositivo. |
| App Store promotional text | Leggi e annota PDF, EPUB, MOBI e TXT. Note, backup e voci di lettura restano nel tuo spazio locale. |
| App Store keywords | lettura,annotazioni,note,PDF,EPUB,MOBI,TXT,offline,libri,studio,fonti,appunti |

**Full description (Apple / Google Play)**

Reading Workspace riunisce lettura, annotazioni e scrittura in uno spazio personale sul tuo dispositivo.

Importa PDF, EPUB, TXT e MOBI legacy senza DRM. Evidenzia i passaggi importanti, crea note collegate al testo e ritrova fonti, appunti e documenti con la ricerca locale.

Puoi anche:

- salvare articoli da un link per leggerli offline;
- creare documenti di scrittura e raccogliere note da più fonti;
- organizzare fonti, note e raccolte;
- scegliere font, dimensione, sfondo e allineamento del lettore;
- leggere a scorrimento, a pagine, parola per parola o con guida per frasi/righe;
- usare voci di lettura opzionali offline e dettare note quando il dispositivo lo supporta;
- esportare documenti, originali e backup locali.

Nessun account è necessario. La libreria e le note restano sul dispositivo; l’app mobile non richiede abbonamenti né invia telemetria. Quando scegli di salvare un link, il dispositivo contatta il sito originale. Le voci opzionali vengono scaricate solo su tua richiesta e poi funzionano sul dispositivo.

Nota: alcuni PDF possono non contenere testo estraibile; i MOBI con DRM o in formati recenti non sono supportati. La disponibilità di dettatura e voci dipende dal dispositivo e dagli asset installati.

### English (`en-GB`)

| Field | Copy |
| --- | --- |
| App name | Reading Workspace |
| App Store subtitle | Read, annotate, keep it |
| Google Play short description | Read your documents, annotate them, and keep notes and sources on your device. |
| App Store promotional text | Read and annotate PDF, EPUB, MOBI and TXT. Notes, backups and reading voices stay in your local workspace. |
| App Store keywords | reading,annotations,notes,PDF,EPUB,MOBI,TXT,offline,books,study,sources,writing |

**Full description (Apple / Google Play)**

Reading Workspace brings reading, annotation and writing together in a personal space on your device.

Import PDF, EPUB, TXT and DRM-free legacy MOBI files. Highlight important passages, create notes linked to the text, and find sources, notes and documents with local search.

You can also:

- save articles from a link for offline reading;
- create writing documents and collect notes from several sources;
- organise sources, notes and collections;
- choose reader font, size, background and alignment;
- read by scrolling, pages, one word at a time, or guided sentences/lines;
- use optional offline reading voices and dictate notes where your device supports it;
- export documents, originals and local backups.

No account is required. Your library and notes stay on your device; the mobile app needs no subscription and sends no telemetry. When you choose to save a link, your device contacts the original site. Optional voices download only when you request them and then run on device.

Note: some PDFs have no extractable text; DRM-protected or newer-format MOBI files are not supported. Dictation and voice availability depend on the device and installed assets.

### Spanish (`es-ES`)

| Field | Copy |
| --- | --- |
| App name | Reading Workspace |
| App Store subtitle | Lee, anota y conserva |
| Google Play short description | Lee tus documentos, anótalos y guarda notas y fuentes en tu dispositivo. |
| App Store promotional text | Lee y anota PDF, EPUB, MOBI y TXT. Tus notas, copias y voces de lectura permanecen en tu espacio local. |
| App Store keywords | lectura,anotaciones,notas,PDF,EPUB,MOBI,TXT,sin conexión,libros,estudio,fuentes,escritura |

**Full description (Apple / Google Play)**

Reading Workspace reúne lectura, anotaciones y escritura en un espacio personal de tu dispositivo.

Importa archivos PDF, EPUB, TXT y MOBI legacy sin DRM. Resalta los pasajes importantes, crea notas vinculadas al texto y encuentra fuentes, notas y documentos con la búsqueda local.

También puedes:

- guardar artículos desde un enlace para leerlos sin conexión;
- crear documentos de escritura y reunir notas de varias fuentes;
- organizar fuentes, notas y colecciones;
- elegir fuente, tamaño, fondo y alineación del lector;
- leer con desplazamiento, por páginas, palabra a palabra o con guía por frases/líneas;
- usar voces de lectura opcionales sin conexión y dictar notas cuando tu dispositivo lo permita;
- exportar documentos, originales y copias locales.

No necesitas una cuenta. Tu biblioteca y tus notas permanecen en el dispositivo; la aplicación móvil no requiere suscripción ni envía telemetría. Cuando eliges guardar un enlace, el dispositivo contacta con el sitio original. Las voces opcionales se descargan solo cuando lo solicitas y después funcionan en el dispositivo.

Nota: algunos PDF no contienen texto extraíble; los archivos MOBI con DRM o de formatos recientes no son compatibles. La disponibilidad de dictado y voces depende del dispositivo y de los recursos instalados.

### Catalan (`ca-ES`)

| Field | Copy |
| --- | --- |
| App name | Reading Workspace |
| App Store subtitle | Llegeix, anota i conserva |
| Google Play short description | Llegeix documents, anota’ls i desa notes i fonts al teu dispositiu. |
| App Store promotional text | Llegeix i anota PDF, EPUB, MOBI i TXT. Les notes, còpies i veus de lectura resten al teu espai local. |
| App Store keywords | lectura,anotacions,notes,PDF,EPUB,MOBI,TXT,sense connexió,llibres,estudi,fonts,escriptura |

**Full description (Apple / Google Play)**

Reading Workspace reuneix lectura, anotacions i escriptura en un espai personal del teu dispositiu.

Importa PDF, EPUB, TXT i fitxers MOBI legacy sense DRM. Ressalta els passatges importants, crea notes enllaçades al text i troba fonts, notes i documents amb la cerca local.

També pots:

- desar articles des d’un enllaç per llegir-los sense connexió;
- crear documents d’escriptura i reunir notes de diverses fonts;
- organitzar fonts, notes i col·leccions;
- triar lletra, mida, fons i alineació del lector;
- llegir amb desplaçament, per pàgines, paraula a paraula o amb guia de frases/línies;
- fer servir veus de lectura opcionals sense connexió i dictar notes quan el dispositiu ho permeti;
- exportar documents, originals i còpies locals.

No cal cap compte. La biblioteca i les notes romanen al dispositiu; l’aplicació mòbil no requereix subscripció ni envia telemetria. Quan tries desar un enllaç, el dispositiu contacta amb el lloc original. Les veus opcionals només es baixen quan les demanes i després funcionen al dispositiu.

Nota: alguns PDF no tenen text extraïble; els fitxers MOBI amb DRM o formats recents no són compatibles. La disponibilitat del dictat i de les veus depèn del dispositiu i dels recursos instal·lats.

## 3. Screenshot kit: required native captures

### Important status

There are **no store-submittable screenshots in this repository yet**. This environment has no Xcode/iOS simulator and the Flutter app is not configured for web rendering, so no native screen has been fabricated or labelled as a capture. The available editorial image at [`../store-assets/feature-graphic/reading-workspace-editorial-v1.png`](../store-assets/feature-graphic/reading-workspace-editorial-v1.png) is an AI-generated *press/feature-graphic concept*, not a product screenshot and must not be submitted as an in-app screen.

### Capture setup

- Capture the same curated, fictional library on real iOS and Android hardware/emulators. Never show a user’s real books, links, notes, contacts or notifications.
- Use the four in-app languages and make **four separate exports** for any screen that contains headline copy or visible system/app UI text: `it-IT`, `en-GB`, `es-ES`, `ca-ES`.
- iOS: capture at the largest required iPhone Dynamic Island resolution available in the current App Store Connect matrix (currently 1290 × 2796 for iPhone 17e/16e/14 class or 1320 × 2868/1260 × 2736 where the exact target device applies). Submit PNG/JPEG without alpha. If iPad is enabled, add the required 13-inch iPad set.
- Android: capture the production app on a current portrait phone; export lossless PNG and validate the exact accepted size in Play Console at upload. Do not add device frames unless the final composition remains an accurate app screenshot.
- Use the actual app icon from `assets/branding/app-icon.png`; do not create a store icon from the editorial image.
- Ensure the locale override is set inside **Settings → App language** before each capture, restart the app, and verify every visible label.

### Storyboard: 6 screenshots per locale (ranked)

| # | In-app state to capture | Overlay headline: IT / EN / ES / CA | Why it earns its place |
| --- | --- | --- | --- |
| 1 | Populated Home with “Continue reading”, a few recent sources, a recent writing document and note previews. | **La tua lettura, nel tuo spazio** / **Your reading, your space** / **Tu lectura, tu espacio** / **La teva lectura, el teu espai** | Establishes local, personal workspace—not a bookstore. |
| 2 | Reader with a realistic fictitious EPUB/TXT passage, yellow highlight and linked-note marker visible. | **Leggi e annota senza perdere il filo** / **Read and annotate without losing the thread** / **Lee y anota sin perder el hilo** / **Llegeix i anota sense perdre el fil** | Core reading and annotation value. |
| 3 | Source notebook / note editor showing a linked source quote and an editable note. | **Dalle fonti alle tue idee** / **From sources to your ideas** / **De las fuentes a tus ideas** / **De les fonts a les teves idees** | Shows the differentiator: source-linked writing. |
| 4 | Library/Documents/Collections view with several fictional source formats and a collection. | **Tieni insieme fonti, note e documenti** / **Keep sources, notes and documents together** / **Reúne fuentes, notas y documentos** / **Aplega fonts, notes i documents** | Demonstrates organization and breadth without exaggerated claims. |
| 5 | Reader settings with typography/palette controls, or guided-reading view with active sentence. | **Un ritmo di lettura tutto tuo** / **A reading rhythm that fits you** / **Un ritmo de lectura a tu medida** / **Un ritme de lectura fet per a tu** | Supports personalization/accessibility. Do not imply medical benefit. |
| 6 | Offline voices settings or audio player following a highlighted sentence. | **Ascolta con voci offline opzionali** / **Listen with optional offline voices** / **Escucha con voces opcionales sin conexión** / **Escolta amb veus opcionals sense connexió** | Communicates feature with its important qualification. |

Recommended design: use one short headline maximum, a quiet solid/tonal top band or genuine negative space, and no price, rank, review quote, competitor name, “best”, “#1” or unverifiable security badge. Google explicitly advises localizing screenshots with text; Apple requires screenshots to follow Review Guidelines. [Google screenshot guidance](https://support.google.com/googleplay/android-developer/answer/13393723?hl=en), [Apple Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

### Fictitious demo content (safe for screens)

- Source titles: *The Quiet Margin*, *Notes on Walking*, *A Small Atlas of Attention*.
- Collection: *Reading notes* / local translation.
- Body excerpts: write original 2–3 sentence passages for the shoot; do not use copyrighted book excerpts or publisher covers without rights.
- Highlight: “Attention grows where we choose to return.”
- Linked note: “Compare this image with the opening argument; add to the draft.”

### Capture checklist and acceptance gate

1. Fresh install or isolated demo workspace; airplane mode after the fictitious documents/voice have been prepared, except when deliberately showing a user-requested link capture.
2. No red debug banner, system toast, raw file path, notification, account data, development build label or permission dialog in the final image.
3. The exact feature works on the target device; do not stage a non-functional control.
4. Check each screenshot at 100%: readable type, no clipped overlays, correct language, no counterfeit content/brands.
5. Export a manifest: filename, locale, OS/device, pixel dimensions, state, app build, reviewer initials and checksum.
6. Re-open the PNG/JPEG to verify no alpha for App Store submission.

## 4. Store configuration and compliance hand-off

### Must be completed by the publishing owner

- Register the exact iOS bundle identifier and Android application ID from the release configuration; preserve the established identities so updates retain local data.
- Provide real **support URL**, **marketing URL** (optional), **privacy-policy URL** and support email. They are not present in this repository. The Apple privacy-policy URL is a required app-information field when applicable; do not use a placeholder.
- Complete Apple’s age-rating questionnaire and Google’s current content-rating/data-safety forms against the actual release build.
- Reconcile the data-safety answers with implementation and every included SDK, including Flutter plugins. Do not infer “no data collected” solely from an app feature claim; audit release network traffic and vendor disclosures first.
- Declare microphone access only for user-initiated dictation; wording is already localized in iOS `InfoPlist.strings`. Review Android `RECORD_AUDIO`, `INTERNET`, foreground media playback and wake-lock usage in the release manifest.
- Explain in the privacy policy: local storage; user-requested website fetches for link capture; optional voice-pack downloads; no account/analytics/telemetry/backend in the standalone app; local backup/export; microphone/dictation handling; support contact and deletion instructions.
- Validate in release builds: install/update preservation, import/export, offline reader, article capture, optional voice installation/playback, dictation, Android share receipt, iOS share extension, permissions, accessibility and all four locales.

### Required release evidence

| Item | Owner | Evidence |
| --- | --- | --- |
| iOS signed archive and Android App Bundle | Release engineer | CI/build artefact plus version/build IDs |
| Device acceptance | QA | Per-device checklist and failures/retest log |
| Privacy/network audit | Engineering + privacy owner | Release traffic log, dependency review, final policy URL |
| Metadata proofread | Native-language reviewer | Four locale sign-offs |
| Store assets | Design + QA | Screenshot manifest and source captures |
| Legal/content rights | Publisher | Rights confirmation for all screenshot/demo text and imagery |

## 5. Launch-strategy brief for the next agent

### Objective

Obtain qualified installs from readers/writers who value an account-free local workspace, then learn whether the promise of private local reading, annotation and source-to-note writing is understood before scaling acquisition.

### Constraints that shape strategy

- This mobile product is free/local and has no in-app subscription; do not market the cloud/web subscription as available in the mobile app.
- No telemetry is built in. Measurement must be privacy-respecting, opt-in where required, and legally reviewed; baseline store-console aggregates and campaign links are not a substitute for product analytics claims.
- Launch languages: Italian, English, Spanish and Catalan. Treat Catalan as a first-class localized experience rather than a Spanish variant.
- No content catalogue: acquisition should target workflows, not promises of free books or book discovery.

### Proposed 0–90-day plan (to validate, not execute blindly)

| Phase | Goal | Activities | Decision signal |
| --- | --- | --- | --- |
| Pre-launch (2–3 weeks) | Remove release risk and establish message fit | Device QA; store asset production; privacy policy; recruit 15–30 language-balanced testers; interview them with two positioning variants. | Store approval readiness; testers can accurately say “my own documents, local workspace.” |
| Launch (weeks 1–2) | Learn which message/listing converts | Publish localized listings; send a small creator/researcher/writer outreach batch; use separate Apple custom product pages / Play listing experiments where available and policy-compliant. | Listing conversion, install quality feedback, support themes; no unreviewed paid scale. |
| Iterate (weeks 3–6) | Improve activation without inventing tracking | Address recurring onboarding/format/permission confusion; refresh the first two screenshots and short description based on qualitative feedback; publish transparent release notes. | Fewer repeated support blockers and clearer first-session comprehension. |
| Focus (weeks 7–12) | Choose one primary audience/channel | Double down only on the segment that demonstrates clear voluntary adoption and referral; produce a workflow-specific product page. | Retained use can be assessed through opt-in research and store cohorts, not hidden tracking. |

### Message pillars and campaign angles

1. **A reading place that belongs to you.** “No account required” + local library/notes. Avoid absolutist security language.
2. **From a highlighted passage to a working thought.** Reader + source-linked note + document flow.
3. **Read the formats you already have.** PDF/EPUB/TXT/legacy DRM-free MOBI—state limitations in support content, not headline creative.
4. **Language and pace on your terms.** Four interface languages; optional offline voices; reading modes and appearance controls.

Potential channel tests: reading/writing newsletters, university/research communities, privacy/digital-sovereignty communities, stationery/knowledge-management creators, and Catalan-language tech/culture publications. Each outreach needs a native-language pitch, no misleading privacy promise, and a disclosure if compensated.

### Questions the launch agent must answer before budget allocation

- Which of the four audiences has a verified recurring problem that the current app solves better than their existing reader/notebook combination?
- Is the preferred entry hook “private/local”, “annotation-to-writing” or “offline reader”? Test one proposition per landing/product page.
- What support capacity exists for import failures, voice downloads, permission questions and device-specific speech?
- What consent/legal basis and data minimisation approach governs any campaign analytics, mailing list or tester research?
- Which localized screenshots and first sentences deliver the best honest comprehension—not merely the highest tap rate?

## 6. Asset inventory

| Asset | Status | Intended use |
| --- | --- | --- |
| `assets/branding/app-icon.png` | Existing app asset | Source for platform-compliant icon export; do not alter casually. |
| `store-assets/feature-graphic/reading-workspace-editorial-v1.png` | Created 11 Nov 2026; AI-generated, 1122×1402 | Press/feature-graphic concept only. Add copy externally after rights/policy review; not an app screenshot. |
| Localized 6-screen capture sets | Pending native device capture | Store screenshots: 4 locales × iOS/Android target dimensions. |
| Privacy policy/support pages | Pending | Mandatory operational store links; content requires legal/product-owner approval. |

## 7. Known release blockers / limitations

- There is no native iOS simulator/Xcode in the current production environment, so screenshots and native acceptance have not been verified here.
- The Flutter project is mobile-only and is not configured for web rendering; a web preview cannot stand in for a native capture.
- Store-console requirements, SDK declarations, privacy forms and screenshot size matrices may change. Recheck official console guidance immediately before submission.
- The working tree contains unrelated in-progress changes under `mobile/` (iOS share-extension safety/configuration). Do not fold them into marketing assets or claim their store acceptance without the implementing engineer’s verification.
