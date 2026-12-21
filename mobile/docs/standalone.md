# Standalone boundary — 2026-10-23

The local-only architecture below remains the free-mode and startup boundary. A build may additionally opt into [Premium sync](features/offline-sync.md) with an HTTPS origin and explicit foreground sign-in against an active entitlement. Old stored sessions and OS jobs never enable this transport.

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

The installed app remains usable entirely through local SQLite and original files. Settings can open the configured [Premium web landing](features/subscriptions.md) in the external browser. Account creation, activation and the cloud workspace belong to the separate website. Article downloads contact only the user-selected source website. Existing signed-in workspaces open their same local database with all content retained, even when their stored entitlement is still active or a migration was interrupted.

## Contracts and implementation

`WorkspaceApi.requireBackend` rejects unauthenticated transport. `WorkspaceRepository.restoreMode` forces `local` and clears in-memory credentials without deleting account bindings, records, files, tombstones, outbox, stable UUIDs or immutable migration snapshots. Local edits can move a previous legacy immutable snapshot to the recovery metadata key using the existing preservation mechanism. Startup cancels previously scheduled Workmanager tasks; its retained callback is a no-op for OS deliveries already queued. Local capture, search, export and speech do not require a cloud configuration.

The app has no path dependency, generated API dependency or runtime filesystem access to the cloud project. The Premium adapter uses the versioned HTTP API with explicit authentication and verified entitlement. Initial activation uses a resumable snapshot and complete acknowledgement while preserving code-point locators, originals, SQLite paths and existing UUIDs.

## Validation

Repository tests use real SQLite with a throwing backend client, preload an active old entitlement/synced mode, and verify startup becomes local, all transport entry points reject, upgrade rejects, sync has no traffic, and notes and interrupted snapshots remain unchanged. Existing local reader, annotations, original exports and capture regressions remain applicable. Previous tests expecting the mobile app to activate cloud mode have been replaced by the standalone contract; cloud snapshot validation belongs to the separately tested Python service.

## Limitations

Account creation and activation are web workflows. Old account databases remain on disk and multiple old caches are opened individually rather than merged. ZIP import opens a separate workspace and preserves previous workspaces. See [local backup](features/local-backup.md). Native-platform and OS speech/egress acceptance require real-device tests. Device encryption is a platform responsibility.
