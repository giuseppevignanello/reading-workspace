# Translation native batch safety

Date: 2026-11-18. Status: implemented; affected-device acceptance pending.

Investigation of mariannmt_wrapper 1.0.4's bundled Bergamot source found a
predictable process termination in `BatchingPool::BatchingPool`: it calls
`ABORT_IF(max-length-break * max-length-factor > mini-batch-words)`. The old
configuration used 256, the implicit factor 3, and a batch capacity of 256.
The constructor runs at model load, before translating even a short sentence.
Marian defaults to `std::abort`, so neither the wrapper's C++ exception handler
nor Dart's catch can display this error. This explains a code-level crash path
immediately after installation, independently of total RAM. No device/log was
available to establish whether this was the reported phone's only failure.

Use a 64-token input break with explicit factor 3 and batch capacity 256:
192 <= 256. Keep one CPU thread, 64 MiB initial workspace, int8 base-memory
models, two-beam search and one resident direction. Bergamot wraps long inputs
internally; Flutter's sentence/source Unicode anchors are unchanged. Do not
increase batch/workspace to mask the invalid configuration. Retain released
models rather than substituting unqualified language packs. Mozilla's current
[catalog](https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/db/models.json)
lists only released base-memory models for en-it/it-en (31,561,787 weight bytes
each); it does not offer a released tiny alternative for those directions.

Before each native direction, Android reports ActivityManager's lowMemory,
availMem and system threshold through a local boolean channel. Refuse inference
when lowMemory is true or availMem is below max(system threshold, 384 MiB), with
a localized actionable message. This is a conservative admission heuristic, not
a measured peak-RSS cap or a guarantee against OS termination. iOS has no memory
admission probe in this change. No network memory/model fallback exists.

A flushed `translation-models/mozilla-v2/native-job.pending` marker contains only
`running`, never source text. It surrounds native initialization/load/inference
and cleanup. Normal success/errors delete it. Process death leaves it: the next
native attempt consumes it and reports unexpected interruption, possible memory
or engine failure, preserved originals/notes, and a manual retry suggestion.
This also detects force-stop/power loss; it deliberately does not diagnose OOM.
A further explicit attempt can retry. No startup/background inference is added.
Existing original files, SQLite records, UUIDs and source locators are untouched;
translation:v2 cache keys/results remain compatible and completed results survive.

Validation: regression tests exercise the actual config's native capacity
invariant, refusal before native work, interrupted-marker warning/manual retry,
and marker cleanup on normal success and ordinary failure. Existing offline
installation, Unicode/source projection and local-only tests remain applicable.
Android compilation checks the platform integration. Native translation quality,
4 GB peak memory, concurrent speech and OS-kill behavior need physical testing.

Verification on 2026-11-18: all 40 targeted tests passed across
`local_translation_test`, `local_first_test`, `reader_text_test`,
`app_language_test` and `reader_interaction_fixes_test`. `flutter analyze`
reported no issues; `flutter build apk --debug --no-pub` succeeded. Build emitted
existing Workmanager/Kotlin and SDK XML version warnings. No phone was connected
in `adb devices`; this is not native translation/RAM acceptance.
