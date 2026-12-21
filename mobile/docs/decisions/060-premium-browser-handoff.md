# Decision 060 — Premium browser handoff

An explicit tap in Settings may open the public Premium landing through the native external URL launcher. A build-time HTTPS URL keeps the mobile project independently deployable and avoids hardcoding a host before deployment. An unconfigured build shows the upcoming option with no launch action.

The browser owns website navigation and account state. The app supplies only the configured URL and never uses browser state to activate transport. Local SQLite, original files, existing annotations and interrupted snapshots stay on device. Native synchronization remains a separate integration requiring complete acknowledgement.
