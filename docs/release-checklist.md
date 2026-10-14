# Controlled-release checklist

Automated source tests passing is not a release approval. Check each item with dated evidence.

- [ ] Android SDK build and signed physical/emulator verification.
- [ ] Full Xcode build; Runner and ShareExtension provisioning and app-group capability.
- [ ] Android/iOS cold/warm sharing, logged-out share persistence, offline capture, reconnect, and background retries.
- [ ] Native PDF rendering/offline cache, passage highlights, and cross-device progress.
- [ ] Conflict resolution on two real clients without losing draft content.
- [ ] Desktop/tablet/phone web acceptance, keyboard access, and pagination.
- [ ] Production TLS, cookie/CSRF/CORS configuration, secure tokens, and trusted ingress configuration.
- [ ] Restricted PostgreSQL runtime role, ownership checks, content/pivot RLS, migration separation.
- [ ] Controlled SSRF redirect/rebinding and parser resource-exhaustion review with network egress protections.
- [ ] Private encrypted database/object/backup storage and documented key recovery/rotation.
- [ ] Real provider integration, retention/training agreement, consent, citation and metering/error behavior.
- [ ] Account export/deletion, backup-retention disclosure, and local cache privacy policy.
- [ ] Dependency licenses/audits and content-extraction/legal/privacy review appropriate to launch.
- [ ] Worker/queue monitoring, alerting on generic failure rates, and restore drill evidence.
- [ ] Product owner approves remaining format/metadata/billing limitations documented in feature files.

See [status](status.md) for current evidence. Browser extension, multi-source AI, semantic retrieval, advanced PDF coordinates, and billing rollout must not be represented as completed P0 functionality.
