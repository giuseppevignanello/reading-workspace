# Decision 028 — Premium mobile uses the existing versioned API

The direct HTTPS client opts in with an existing Premium account. Native credentials are scoped to the current process. The local free workspace starts anonymously and retains all content.

Reuse snapshot staging and atomic completion for mobile pushes. Raise only the migration original limit to match mobile's 100 MiB original-file limit, and accept existing mobile MOBI records and bibliographic sources without re-extraction. Introduce cursor-based keyset pull as an additive `/api/v1/sync` response option. Client mappings preserve local IDs and the same Unicode code-point offsets. Keep conflicting edits pending for review rather than silently accepting a stale write.

Manual operator grants support a production pilot without live billing. AWS infrastructure and signed in-place store upgrades require the documented [release acceptance](../aws-premium-rollout.md).
