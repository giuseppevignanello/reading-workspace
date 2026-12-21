# Quolivra

Two independent projects, ready to move into separate repositories:

- [`mobile/`](mobile/README.md): Flutter/SQLite Android and iOS application with full anonymous local use and optional, explicitly connected Premium sync.
- [`cloud/`](cloud/README.md): Python FastAPI API, durable extraction/synchronization workers, PostgreSQL and React/TypeScript web application. Web content requires an active subscription.

Each directory owns its dependencies, configuration, setup and documentation. Neither project imports the other's source or requires its checkout. Premium integration uses the versioned cloud HTTP API.

The preview uses web registration followed by a manual, time-limited Premium grant. Connect that account from **Settings → Connect Premium** in a configured mobile build. Follow the [AWS and store rollout](cloud/docs/aws-premium-rollout.md) and [mobile configuration](mobile/docs/features/subscriptions.md).

Existing local data and source files are retained. Cloud data conversion is explicit, read-only at the source, validated before import, and atomic at the target. See [architecture decision](cloud/docs/decisions/022-python-and-independent-projects.md) and [product specification](design-doc.md).
