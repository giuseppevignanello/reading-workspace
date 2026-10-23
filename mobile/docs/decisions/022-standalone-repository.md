# Decision 022 — Standalone mobile repository

Approved 2026-10-23: this folder is independently movable/buildable, owns all Flutter dependencies, fixtures, native projects and local documentation, and contains no working backend transport or purchase flow. Preserve installed identities, databases, originals, source locators, stable UUIDs, annotations, outbox and recovery snapshots. Future integration uses a separately implemented HTTP adapter and complete acknowledgement before sync. See [behavior, implementation, validation and limitations](../standalone.md).
