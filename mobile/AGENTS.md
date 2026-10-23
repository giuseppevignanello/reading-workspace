# Mobile project

This directory must build independently with Flutter. Read README.md, docs/standalone.md and relevant docs/features/*.md before editing. All content remains local SQLite/original files. No backend, AI, billing or telemetry transport, even with old sessions, entitlements or background jobs. Direct user-requested article downloads and OS-local speech are separate local features.

Preserve installed package/bundle/app-group identity, existing database paths, stable record UUIDs, originals, annotations, tombstones, outbox, recovery snapshots and source locators. Future cloud support must use an explicit HTTP adapter and complete acknowledgement before sync; never infer consent from retained account metadata. Update feature documentation, test domain/preservation behavior, and do not claim native-device acceptance from widget tests.
