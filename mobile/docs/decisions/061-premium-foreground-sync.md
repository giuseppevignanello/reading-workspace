# Decision 061 — Opt-in foreground Premium sync

Builds can configure an HTTPS cloud origin. Startup stays anonymous and local. The user explicitly signs in to an existing account and authorizes uploading the current workspace. Only a verified active subscription can proceed. Existing authenticated workspace metadata never grants access, live bearer tokens stay in memory, and Workmanager remains inactive.

Keep local IDs and existing file/cache paths. Record cloud IDs and versions separately, validate the entire acknowledgement before activating sync, and transact cursor/application changes together. Account binding is per workspace and origin. Free mode, missing originals, interrupted transfer, expired entitlement and competing edits all preserve local data. Browser checkout, store policy and signed upgrade acceptance are separate release steps.
