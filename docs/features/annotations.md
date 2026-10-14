# Notes and highlights

## User behavior

Free mobile stores and processes this feature locally without an account or backend call. Cloud/web access requires an active subscription; see [local-first](local-first.md), [subscriptions](subscriptions.md) and [migration](local-cloud-migration.md). Local export includes originals and annotations; cancellation never deletes device content.

Create standalone/source-linked notes; edit notes without silently discarding a concurrent draft. Select text within one passage to highlight it; add a passage note. Open a saved highlight or AI citation at its source.

## Contracts and implementation

`Note`, `Highlight`, notes/highlight routes, Unicode code-point locators with exclusive end and source hash. Mobile stages data and operations atomically. Server checks selected text against the source.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Exact-locator and foreign-source tests, note conflict preservation test, mobile conflict/draft tests, web Unicode and stale-range tests.

## Limitations and future changes

Web highlights currently span one passage. PDF annotations use extracted page text rather than visual coordinates. Resolve stale locators after changed extraction by checking the source; do not rewrite them silently.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
