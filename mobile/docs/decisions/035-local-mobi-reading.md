# 035 — Local legacy MOBI extraction

Date: 2026-10-30

EPUB already has a local archive/spine parser. Add a bounded pure Dart legacy MOBI text parser to the same import/representation/reader pipeline, preserving original bytes before extraction. No remote conversion, executable, backend or dependency is needed.

Support uncompressed and PalmDOC records, UTF-8 and Windows-1252, concatenation before text decoding, and per-record trailing data. Read a dual-format book through its legacy rendition. Reject DRM, KF8-only and HUFF/CDIC explicitly instead of producing incomplete reconstructed KF8 markup. Limit file/record/text sizes and validate offsets and back references before use. MOBI illustrations and internal navigation are deferred.

The binary field layout was checked against [KindleUnpack header definitions](https://github.com/kevinhendricks/KindleUnpack/blob/master/lib/mobi_header.py). This project does not bundle KindleUnpack.

Existing UUID, original-file, hash, passage, annotation and backup contracts apply; add local `type: mobi` without altering existing records or cloud validation. Future integration must negotiate this type explicitly. See [capture](../features/capture.md#local-ebook-formats--2026-10-30) for behavior, limits and validation.
