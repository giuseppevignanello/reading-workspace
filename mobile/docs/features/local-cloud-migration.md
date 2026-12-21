# First Premium synchronization

Open the existing local workspace first, then select **Settings → Connect Premium**. The website creates accounts and grants are explicit. Once access is verified, the app snapshots the current workspace using exact payload hashes, stable UUIDs and the hashes and sizes of originals. A restart can resume the same staged batch after sign-in. Legacy interrupted snapshots and outbox stay on-device.

The app checks the acknowledged workspace ID, entity counts, unique mappings, owner and versions. It applies the remote-to-local mapping in a single SQLite transaction, retaining local integer IDs, original files and device checkpoint keys. It then pulls the authoritative subscribed workspace. In-flight local edits stay dirty and must be included before initial activation completes. A broken or partial acknowledgement leaves local mode available.

The snapshot hashes existing original-file BLOBs through the same bounded SQLite reads used by the local reader, backup and upload. The sync regression covers a 3 MiB original, verifies its uploaded hash and preserves the local note, Unicode highlight and position across an interrupted activation.

SQLite schema, package names, share-group ID and database basenames are independent of Premium. When a saved absolute path is stale after an OS update, the app checks for the same database basename in the current database directory. This is path resolution, without copying or moving SQLite.

Malformed payloads, conflicting cloud versions, missing original files and server-declared bounds can prevent acknowledgement. A failed transfer keeps the pending snapshot available on the device. Retry the same account after transient failures and export a local backup before troubleshooting persistent conflicts. See [sync](offline-sync.md).
