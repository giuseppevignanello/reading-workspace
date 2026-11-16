# Local sentence translation

Date: 2026-11-16. Status: implemented; physical-device quality/RAM acceptance pending.

The baseline is Mozilla's released Marian/Bergamot int8 `base-memory` model,
not ML Kit or word-by-word translation. Source and target are restricted to
Italian, Catalan, English and Spanish. Non-English pairs pivot through English.
The official GCS registry uses hyphenated pair keys (`en-it`, not `enit`). Only
user-requested acquisition contacts that registry and its model bucket; installed
models and all text inference work without network. No document content enters
HTTP requests. All 18 required asset endpoints were checked with HTTP HEAD (200).

Downloads stream through gzip into partial files; declared sizes and hashes are
checked before rename and installation marker publication. The registry record
and MPL text accompany installed assets. Models and sources are attributed via
the bundled Flutter license page. Distribution must retain native component
notices and provide the corresponding MPL-covered sources, including any changes;
credits alone are not a complete source-distribution arrangement.

Inference is serialized in a native worker, with one direction loaded at a time,
one CPU thread, 64 MB configured workspace and model-cache cleanup after each
sentence. The idle BlockingService is reused: wrapper 1.0.4's reset=true drops
its pointer without deleting it, leaking a service on every sentence. No
model loads on startup, restore or background tasks. Android API 28 is required
by the native wrapper. These constraints target 4 GB phones, but are not a
measured peak-RSS guarantee; real Android/iOS benchmarks remain required.

Each translated sentence maps to the original Unicode code-point sentence range.
Selections, notes and highlights save the original quote/locator using the
existing repository validation. This is deliberately sentence-level, not a claim
of word alignment. UUIDs, original files and canonical source text are unchanged.

The reader switches to vertical scrolling, publishes each completed sentence,
and keeps an explicit original/translation switch visible during work, errors
and selection. Untranslated tails still display the original. The current
passage is prioritized; completed sentence results are stored in local metadata
under `translation:v2:<hash>`, hashing source sentence, language pair and installed
model records. Legacy v1 caches are not reused. Partial jobs retain completed
results; restart reuses them. Selection translation is transient.

Validation: 26 targeted tests pass for sentence/Unicode mapping, necessary pivot
directions, registry download/verification/offline reuse, reader projection,
selection toolbar and interface languages. Android debug APK compilation passes.
Model quality on representative prose,
long-sentence behavior and 4 GB device memory remain release acceptance work.

Crash correction: Marian's BinaryShortlistGenerator parses its optional second
shortlist argument with `std::stoi`; YAML `false` is invalid. The typed JSON/YAML
configuration now supplies just the shortlist path, retaining the native default
checksum check. A regression covers this boundary. Settings is always the last
header action, including during selection; selection actions scroll on narrow
screens. No connected Android device was available for crash-log confirmation.
