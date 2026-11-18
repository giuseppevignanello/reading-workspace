# Quolivra product name — 2026-11-18

## Decision

The product name is Quolivra across application presentation and product documentation. The web title, sidebar and sign-in/subscription screens, FastAPI service title and extraction User-Agent use Quolivra. The Python distribution is `quolivra-cloud`; the import package remains `workspace`. Cloud JSON downloads suggest `quolivra.json`.

## Compatibility

This is a presentation change, with no data migration or new network behavior. Retain installed package/bundle/app-group identities, signing keys, database paths, stable UUIDs, original files, annotations and Unicode source locators. Retain legacy backup format tags and native channel identifiers so existing backups and adapters remain compatible. Existing checkout paths, signing-key examples, historical artifact filenames and supplied original artwork filenames remain literal references to retained files. Cloud Compose/database identifiers remain stable for existing deployments. Generic prose about a reading workspace describes the activity rather than the brand.

Mobile stays anonymous/local; cloud ownership and active-subscription gates remain unchanged. No cross-project build dependency is introduced.

## Validation and limitations

Search source and documentation for the former name, distinguishing product labels from retained compatibility identifiers and file paths. Run web tests/build/lint, backend domain/authorization tests, mobile analysis and affected export/reader/backup tests. Results are recorded in each project's app-icon feature document. Native launcher/share-sheet/audio display and signed upgrade acceptance require device validation; rebuild/reinstall an update with the existing identity and signing key to refresh native labels. No store listing is published by this source change.
