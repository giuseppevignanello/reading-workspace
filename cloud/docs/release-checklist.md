# Controlled-release checklist

The approved tier boundary is [free local mobile](features/local-first.md) versus [subscribed cloud/web](features/subscriptions.md). Accounts alone do not grant cloud access. [Migration](features/local-cloud-migration.md) documents UUID snapshots, exact files/passages, atomic acknowledgement, conflicts and limits. The [tier decision](decisions/003-local-free-cloud-subscription.md) supersedes earlier account-required/cache-only assumptions.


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

## Local-first and subscription acceptance

- Cold-start free mobile in airplane mode without account/API configuration. Import PDF/EPUB/TXT, edit/search/annotate/export; instrument backend transport and confirm zero requests.
- Activate paid/trial/promo entitlement; kill the app during record/file upload and after server completion, then resume without duplicates/content loss. Test clock expiry and revoked access.
- Test native store sandbox purchase, restore, cancel, refund and expiry; Stripe test checkout/portal/webhook reordering; reject wrong signature/customer/price. Confirm checkout return alone does not activate.
- Expire a subscription after originals finish caching: mobile remains readable/editable locally; unpaid web does not poll content endpoints.
- Configure subscription disclosures/support links, notice delivery and backup lifecycle before enabling automatic cloud purges.
- Exercise large libraries near migration bounds and cloud conflicts before broad launch; snapshot conflict merge UI and unlimited streaming are not included in P0.
