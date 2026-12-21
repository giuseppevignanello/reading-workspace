# Decision 027 — Premium web preview

The cloud web client owns the public `/premium` landing. Its account links use the existing registration and sign-in flow. The landing renders without calling the workspace API. A user who signs up still receives no entitlement.

For the preview, operators activate an existing account by normalized email with the local/testing CLI. The grant reuses the time-bounded subscription record and existing API authorization. With checkout disabled, the web gate explains manual activation and can recheck entitlement without signing out. Billing rollout and production hosting are separate deployment work.

Mobile may hand the configured landing URL to the external browser on explicit tap. There is no API or data exchange between the browser and the local workspace. Future native synchronization still depends on explicit integration, complete snapshot acknowledgement and atomic local application.
