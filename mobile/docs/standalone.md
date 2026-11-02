# Standalone boundary — 2026-10-23

## Explicit local voice downloads — 2026-11-02

The founder authorized optional foreground downloads of public Piper voice assets
for Italian, Spanish, Catalan and English. This is an asset-installation exception,
alongside direct article capture, not an operational backend/AI inference client.
The bundled catalog has fixed public URLs, sizes and hashes. There are no startup
downloads, model update jobs, document uploads, cloud fallbacks or entitlement
checks. Inference and temporary audio stay local. All existing transport rejection,
restored-session and source/annotation preservation contracts below remain in
force. See [audio](features/audio.md) and [decision 039](decisions/039-downloadable-local-reading-voices.md).

## User behavior

The installed app remains usable entirely through local SQLite and original files. No account, upgrade, subscription, cloud AI or backend sync flow is exposed. Article downloads contact only the user-selected source website. Existing signed-in workspaces open their same local database with all content retained, even when their stored entitlement is still active or a migration was interrupted.

## Contracts and implementation

`WorkspaceApi.requireBackend` rejects every transport unconditionally. `WorkspaceRepository.restoreMode` forces `local` without deleting account bindings, records, files, tombstones, outbox, stable UUIDs or immutable migration snapshots. `upgrade` is unavailable. Local edits can move a previous immutable snapshot to the recovery metadata key using the existing preservation mechanism. Startup cancels previously scheduled Workmanager tasks; its retained callback is a no-op for OS deliveries already queued. Local capture, search, export and speech do not require a cloud configuration.

The app has no path dependency, generated API dependency or runtime filesystem access to the cloud project. SDK/plugin dependencies are declared here. The current disabled API seam is not a usable cloud client. Future integration requires a separately configured HTTP adapter, explicit authentication and verified entitlement, contracts with code-point source locators, resumable complete snapshots and acknowledgement before any synchronization switch. It must preserve originals/annotations and existing UUIDs; do not reactivate transport from old stored flags.

## Validation

Repository tests use real SQLite with a throwing backend client, preload an active old entitlement/synced mode, and verify startup becomes local, all transport entry points reject, upgrade rejects, sync has no traffic, and notes and interrupted snapshots remain unchanged. Existing local reader, annotations, original exports and capture regressions remain applicable. Previous tests expecting the mobile app to activate cloud mode have been replaced by the standalone contract; cloud snapshot validation belongs to the separately tested Python service.

## Limitations

No cloud import/sync, store purchase or account management exists in the mobile UI. Old account databases remain on disk; automatic merging of multiple old caches remains deferred. ZIP import now opens a separate workspace and preserves previous workspaces; see [local backup](features/local-backup.md). Native-platform and OS speech/egress acceptance require real-device tests. Device encryption is a platform responsibility; there is no end-to-end encryption claim.
