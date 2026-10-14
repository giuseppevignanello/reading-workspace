# Reading Workspace

Implement the approved P0 scope and local-free/cloud-subscription pivot in design-doc.md. Mobile defaults to anonymous local mode with no backend, AI or telemetry calls. Web and all cloud content routes require a separate active subscription. Preserve every local source, original file and annotation during migration; switch to sync only after full acknowledgement. Read docs/README.md and the relevant feature document before changing a feature. Backend: Laravel; web: React/TypeScript; mobile: Flutter/SQLite. Keep API contracts and cross-platform locators aligned.

Every feature change must update its docs/features/*.md document with user behavior, API/data contracts, implementation notes, validation, and limitations. Record significant architectural choices in docs/decisions/. Never claim unverified platform acceptance or zero-access encryption. Test domain and authorization behavior. Keep secrets and generated dependencies out of version control.
