# Deferred local cloud migration

This standalone mobile release has no cloud account, billing, AI or synchronization flow. Historical local snapshot and UUID/version formats are preserved for recovery and future explicit API integration. Nothing is uploaded; original files and annotations remain on device. See [current standalone behavior and validation](../standalone.md). Future integration must be separately implemented, preserve all local content and enable sync only after full acknowledgement.
