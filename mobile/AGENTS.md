# Mobile project

This directory must build independently with Flutter. Read README.md, docs/standalone.md and relevant docs/features/*.md before editing. The free app remains anonymous and local in SQLite/original files. Only an explicit sign-in to an active Premium account can start foreground cloud sync. No legacy session, entitlement, background job, AI, billing or telemetry transport. Direct user-requested article downloads and OS-local speech are separate local features.

Preserve installed package/bundle/app-group identity, existing database paths, stable record UUIDs, originals, annotations, tombstones, outbox, recovery snapshots and source locators. Cloud sync must use an explicit HTTP adapter and complete acknowledgement before activation. Never infer consent from retained account metadata. Update feature documentation, test domain/preservation behavior, and do not claim native-device acceptance from widget tests.
