# Documentation index

This directory is the durable reference for users and future implementation work. Each feature document describes user behavior, contracts, implementation, validation, and limitations. Update the relevant feature document whenever changing behavior.

## Start here

- [Implementation status](status.md): verified behavior and outstanding acceptance.
- [Setup](setup.md): development environment and platform configuration.
- [Architecture](architecture.md): components, trust boundaries, and scaling.
- [API](api.md): authentication, endpoints, payloads, errors, locators, and synchronization.
- [Testing](testing.md): automated suites and manual checks.
- [Deployment and backup](deployment.md): runtime roles, queues, storage, keys, recovery, and retention.
- [Release checklist](release-checklist.md): explicit gates before controlled launch.

## Features

- [Authentication and accounts](features/authentication.md)
- [Capture and extraction](features/capture.md)
- [Readers and progress](features/reading.md)
- [Notes and highlights](features/annotations.md)
- [Collections, tags, and search](features/organization-search.md)
- [Offline synchronization and sharing](features/offline-sync.md)
- [Source-grounded AI](features/ai.md)
- [Privacy, export, deletion, and metrics](features/privacy-data.md)

## Decisions

- [Approved privacy architecture](decisions/001-privacy-architecture.md)
- [Synchronization conflict policy](decisions/002-synchronization.md)

Do not turn a source implementation into a completion claim without the documented acceptance evidence. Credentialed providers, signed native releases, and deployment encryption are configuration and operational work, not automatically guaranteed by source code.
