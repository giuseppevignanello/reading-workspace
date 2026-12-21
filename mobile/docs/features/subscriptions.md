# Quolivra Premium

**Settings → Quolivra Premium** opens the web landing in the device's external browser after a tap. When a landing is unavailable, the row shows **Coming soon on the web**. Anonymous local reading and annotations are available immediately, regardless of website access.

Once the landing has an HTTPS URL, supply it at build time:

```sh
flutter run --dart-define=QUOLIVRA_PREMIUM_URL=https://quolivra.example/premium
```

Replace the example host with the deployed host. The URL must be HTTPS, include a host and contain no credentials, query or fragment. `PremiumLink` passes only that configured URL to the platform launcher.

To enable **Connect Premium**, set a separate build-time define `QUOLIVRA_CLOUD_ORIGIN=https://quolivra.example` with the HTTPS origin alone. The connection signs in an existing account, checks its entitlement, explains the transfer and syncs the current workspace. Free mode starts without a cloud session. Account creation and billing stay on the web. See [Premium synchronization](offline-sync.md).

Widget tests cover the disabled state and verify that an explicit tap sends only the configured destination to the external launcher. Workspace tests continue to forbid backend transport without explicit Premium connection. Native browser handoff and store acceptance are separate checks. See [standalone behavior](../standalone.md) and [decision 061](../decisions/061-premium-foreground-sync.md).
