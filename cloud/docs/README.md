# Documentation index

[Web logo and favicon](features/app-icon.md): artwork, independent generation and validation.

Current architecture: independent Python cloud project; mobile is independently standalone. [Decision 022](decisions/022-python-and-independent-projects.md) supersedes earlier backend/mobile integration descriptions. [Setup](../README.md) and [current evidence](status.md) apply to this rewrite.

This directory is the durable reference for users and future implementation work. Each feature document describes user behavior, contracts, implementation, validation, and limitations. Update the relevant feature document whenever changing behavior.

## Start here

- [Technical and product brief for go-to-market planning](project-brief-for-go-to-market.md): self-contained AI-agent handoff covering implementation, commercial boundaries, claims, and launch constraints.
- [Implementation status](status.md): verified behavior and outstanding acceptance.
- [Setup](setup.md): development environment and platform configuration.
- [Installare l'app Android sul proprio telefono](android-installazione.md): APK debug, firma release, USB e aggiornamenti con conservazione dei dati locali.
- [Architecture](architecture.md): components, trust boundaries, and scaling.
- [API](api.md): authentication, endpoints, payloads, errors, locators, and synchronization.
- [Testing](testing.md): automated suites and manual checks.
- [Deployment and backup](deployment.md): runtime roles, queues, storage, keys, recovery, and retention.
- [AWS and mobile rollout](aws-premium-rollout.md): production hosting, Premium grants, and in-place store update acceptance.
- [Release checklist](release-checklist.md): explicit gates before controlled launch.

## Features

- [Free local reading](features/local-first.md)
- [Cloud subscriptions and Stripe setup](features/subscriptions.md)
- [Local-to-cloud migration](features/local-cloud-migration.md)

- [Authentication and accounts](features/authentication.md)
- [Capture and extraction](features/capture.md)
- [Sources without files](features/external-sources.md)
- [Readers and progress](features/reading.md)
- [Local mobile audio and dictation](features/audio.md)
- [Notes and highlights](features/annotations.md)
- [Collections, tags, and search](features/organization-search.md)
- [Offline synchronization and sharing](features/offline-sync.md)
- [Source-grounded AI](features/ai.md)
- [Privacy, export, deletion, and metrics](features/privacy-data.md)

## Decisions

- [Approved privacy architecture](decisions/001-privacy-architecture.md)
- [Synchronization conflict policy](decisions/002-synchronization.md)
- [Local Free and Cloud subscription architecture](decisions/003-local-free-cloud-subscription.md)
- [Source notebooks and writing drafts](decisions/004-source-notebooks-and-drafts.md)
- [Reader note drawer and checkpoints](decisions/005-reader-note-drawer.md)
- [Portable note formatting](decisions/006-portable-note-formatting.md)
- [Visual note editing and contextual navigation](decisions/007-visual-note-editing-and-navigation.md)
- [Lazy indexed mobile reading](decisions/008-lazy-mobile-reader.md)
- [Mobile prose reflow and source locators](decisions/009-mobile-prose-reflow.md)
- [Automatic device reading checkpoints](decisions/010-device-reading-checkpoints.md)
- [Shared note attachments and independent duplicates](decisions/011-shared-note-attachments.md)
- [Optional mobile page-turning reader](decisions/012-mobile-page-turning.md)
- [Reversible repeated page-margin filtering](decisions/013-repeated-page-margins.md)
- [Application appearance and active reading sessions](decisions/014-application-preferences-and-session.md)
- [Mobile selection annotations](decisions/015-mobile-selection-annotations.md)
- [Note deletion and durable tombstones](decisions/016-note-deletion-tombstones.md)
- [Local native listening and transcript-only dictation](decisions/017-local-native-audio.md)
- [Global audio language and bounded native compatibility probes](decisions/018-global-audio-language.md)
- [Mobile passage media preservation](decisions/019-mobile-passage-media.md)
- [Mobile document exports and reference-only notes](decisions/020-mobile-document-export-and-reference-only-notes.md)
- [Mobile source and writing-document deletion](decisions/021-mobile-source-and-writing-document-deletion.md)

Do not turn a source implementation into a completion claim without the documented acceptance evidence. Credentialed providers, signed native releases, and deployment encryption are configuration and operational work, not automatically guaranteed by source code.

- [Python cloud and independent mobile](decisions/022-python-and-independent-projects.md)

- [External bibliographic sources](decisions/023-external-source-notebooks.md)
- [Premium web preview](decisions/027-premium-web-preview.md)
- [Premium mobile synchronization](decisions/028-premium-mobile-sync.md)
