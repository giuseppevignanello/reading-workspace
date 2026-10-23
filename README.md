# Reading Workspace

Two independent projects, ready to move into separate repositories:

- [`mobile/`](mobile/README.md): standalone Flutter/SQLite Android and iOS application. No backend, account, subscription, cloud AI or telemetry calls.
- [`cloud/`](cloud/README.md): Python FastAPI API, durable extraction/synchronization workers, PostgreSQL and React/TypeScript web application. Web content requires an active subscription.

Each directory owns its dependencies, configuration, setup and documentation. Neither project imports the other's source or requires its checkout. Future mobile integration will use the cloud HTTP API through an explicit adapter.

Existing local data and source files are retained. Cloud data conversion is explicit, read-only at the source, validated before import, and atomic at the target. See [architecture decision](cloud/docs/decisions/022-python-and-independent-projects.md) and [product specification](design-doc.md).
