# AWS and mobile rollout for Premium

This runbook uses an HTTPS Application Load Balancer in front of one EC2 instance, encrypted EBS for private originals, and private Amazon RDS for PostgreSQL. Web and API share an origin such as `https://reading.example.com`. This pilot topology has one application host and one mounted originals volume. Deploy the API, worker and web before the mobile build. The mobile app also works with no cloud origin configured.

## 1. Provision AWS

1. Use one Region. Put the internet-facing ALB in two public subnets. Use an ACM certificate for the actual host, an HTTPS listener on 443, and an HTTP-to-HTTPS redirect on 80. Point the hostname to the ALB with a Route 53 alias or your DNS provider. Use the same hostname for the app, Vite build and API. [ALB HTTPS and security groups](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/infrastructure-security.html) · [Route 53 alias](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html)
2. Register EC2 in an HTTP target group on port 80, with health check `/up`. Allow that port on EC2 only from the ALB security group. Manage EC2 using Systems Manager or a restricted admin access path. Set the ALB idle timeout to at least 300 seconds for staged uploads. Use a dedicated encrypted EBS volume mounted at `/srv/quolivra`. Keep it across instance replacements and verify the mount before starting the service.
3. Create an encrypted RDS PostgreSQL instance in private subnets, disable public access and allow 5432 only from the application security group. Enable automated backups, set a retention window and save a manual snapshot before deployment. Use the RDS CA bundle and `sslmode=verify-full` in the connection strings below. [RDS PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_PostgreSQL.html) · [RDS snapshot](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_CreateSnapshot.html) · [RDS CA bundle](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.SSL.html)
4. With the RDS administrator, create database `reading_workspace` owned by a login `reading_migrator` and create the restricted runtime login `reading_app`. Use separate credentials. In `reading_workspace`, apply the runtime grants from [init-postgres.sh](../scripts/init-postgres.sh) as the database owner, omitting `CREATE ROLE` if you already created it. Verify the migrator can create tables in `public` and that the runtime login cannot bypass RLS.

## 2. Deploy API, worker and browser build

On the Linux host use Docker, Nginx and a pinned checkout of the independent `cloud/` directory. Put secrets in a managed secret store or inject them into root-owned mode-0600 env files outside the checkout. Use separate files for migrations and for API/worker. Keep database passwords out of command history. Write the following settings using the actual deployment values.

```dotenv
APP_ENV=production
SESSION_SECURE_COOKIE=true
WEB_URL=https://reading.example.com
DATABASE_URL=postgresql+psycopg://reading_app:URL_ENCODED_PASSWORD@RDS_ENDPOINT:5432/reading_workspace?sslmode=verify-full&sslrootcert=/run/trust/rds.pem
STORAGE_PATH=/app/private
STORAGE_KEY=GENERATE_ONCE_AND_KEEP
AI_ENABLED=false
```

In the migration env file use the migrator connection string. Leave Stripe variables unset for CLI grants. Generate `STORAGE_KEY` once with `python -m workspace.cli key` inside the backend environment, and securely back it up separately. Reuse it for every release against those originals.

Run the following from the checked-out `cloud/` project. Here `/etc/quolivra/rds.pem` is the RDS CA bundle, and `/srv/quolivra/originals` is a private directory on the mounted volume. Give write access to the non-root container user (`docker run --rm quolivra-backend:RELEASE id workspace` gives the numeric UID/GID). Use an immutable release tag in place of `RELEASE`.

```sh
docker build --tag quolivra-backend:RELEASE backend
findmnt --mountpoint /srv/quolivra
docker run --rm --network host --env-file /etc/quolivra/migrate.env \
  --mount type=bind,src=/etc/quolivra/rds.pem,dst=/run/trust/rds.pem,readonly \
  quolivra-backend:RELEASE alembic upgrade head
docker run -d --name quolivra-api --restart unless-stopped --network host \
  --env-file /etc/quolivra/runtime.env \
  --mount type=bind,src=/etc/quolivra/rds.pem,dst=/run/trust/rds.pem,readonly \
  --mount type=bind,src=/srv/quolivra/originals,dst=/app/private \
  quolivra-backend:RELEASE uvicorn workspace.app:app --host 127.0.0.1 --port 8000 \
  --forwarded-allow-ips 127.0.0.1 --no-access-log
docker run -d --name quolivra-worker --restart unless-stopped --network host \
  --env-file /etc/quolivra/runtime.env \
  --mount type=bind,src=/etc/quolivra/rds.pem,dst=/run/trust/rds.pem,readonly \
  --mount type=bind,src=/srv/quolivra/originals,dst=/app/private \
  quolivra-backend:RELEASE python -m workspace.worker
cd web
npm ci
npm run build
```

For version upgrades, stop the prior API and worker during the snapshot and migration window. Keep their images, and recreate their containers with the new tag only after migrations succeed. Configure the Docker service to require the originals mount at boot. Before accepting article capture traffic, enforce the private-network egress limits in [deployment and recovery](deployment.md) and apply memory/resource limits suitable for the 100 MiB migration path. Run API and worker without instance credentials. When scaling beyond one host, design and verify a storage backend shared by all API/worker instances before routing writes to them.

Publish `web/dist/` to `/var/www/quolivra/current/`. Replace the two subnet placeholders with the actual ALB subnet CIDRs. Keep the ALB in append mode for `X-Forwarded-For`. Nginx trusts the final address inserted by the ALB and forwards that address to the loopback API for login rate limiting. Use this default site in place of the Nginx distribution placeholder. [ALB forwarded headers](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/x-forwarded-headers.html)

```nginx
server {
    listen 80 default_server;
    server_name reading.example.com;
    root /var/www/quolivra/current;
    set_real_ip_from ALB_SUBNET_CIDR_1;
    set_real_ip_from ALB_SUBNET_CIDR_2;
    real_ip_header X-Forwarded-For;
    access_log off;
    client_max_body_size 102m;

    location = /up {
        proxy_pass http://127.0.0.1:8000;
    }

    location /api/ {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_read_timeout 300s;
    }

    location / {
        try_files $uri $uri/ /index.html;
    }
}
```

Check `nginx -t`, reload Nginx, then verify HTTPS `/up`, `/premium`, signup, extraction, owner isolation, Premium expiry and the original-file hash through the actual public hostname. For a registered pilot account:

```sh
docker exec quolivra-api python -m workspace.cli grant reader@example.com \
  --kind promotional --days 30 --production
```

To roll back cloud code, retain access to the last tagged image and browser build. Keep the originals mount and database in place if compatible. For a data restore, stop writers and restore PostgreSQL, originals and the matching storage key into an isolated environment before cutover. Back up PostgreSQL and EBS together while writes are paused, and validate a restore before promoting the first production build.

## 3. Upgrade existing mobile installs

1. Confirm the currently distributed bundle/application ID and release signing identities in both stores. This project uses `com.quolivra.app` on both platforms, iOS share extension `com.quolivra.app.ShareExtension` and group `group.com.quolivra.app`. Keep those identities, the existing Apple team/keychain sharing settings and the Play App Signing identity. Use the existing app records. Choose a build number higher than every previously uploaded build, and the next required marketing version in App Store Connect. [Android updates](https://developer.android.com/google/play/app-updates) · [Apple version updates](https://developer.apple.com/help/app-store-connect/update-your-app/create-a-new-version)
2. Build from `mobile/` with the same signing setup as production. The store build example supplies only the API origin. The public Premium browser link can separately be enabled with `QUOLIVRA_PREMIUM_URL` where allowed for the storefront and product. For release review, document manual provisioning and supply the review team with an active demo account through the store review notes. Verify the applicable policy before attaching checkout or directing users to payment. [Apple App Review, section 3.1](https://developer.apple.com/app-store/review/guidelines/) · [Google Play payments policy](https://support.google.com/googleplay/android-developer/answer/10281818)

```sh
flutter pub get
flutter build appbundle --release --build-name NEXT_VERSION --build-number NEXT_BUILD \
  --dart-define=QUOLIVRA_CLOUD_ORIGIN=https://reading.example.com
flutter build ipa --release --build-name NEXT_VERSION --build-number NEXT_BUILD \
  --dart-define=QUOLIVRA_CLOUD_ORIGIN=https://reading.example.com
```

3. Release first to Play internal testing and TestFlight. On physical Android and iOS devices install the current **store-distributed** build first and create a realistic workspace. Include an original PDF or ebook, a book without a file, Unicode highlights, a note, a draft and a reading position. Export a local backup within the current 256 MiB ZIP limit. Upgrade **in place** through the test track. With airplane mode enabled, open each original, check the exact highlight and note, resume reading, create a new note and export again. Repeat with an older restored local workspace and exercise a library larger than the ZIP limit before promoting the build.
4. With the network back, explicitly connect a Premium test account. Interrupt an original upload, reopen the original locally, finish sync, and compare the file SHA-256 downloaded on the desktop with the original. Mark a cloud reading position on the web, edit a note and create a highlight, then sync on mobile and verify them. Test account expiry/revocation, conflicting edits, and a second device. Confirm that tapping **Disconnect Premium** still leaves locally saved content accessible. Review the [mobile sync behavior and limitations](../../mobile/docs/features/offline-sync.md) when planning acceptance.
5. Promote gradually through the existing store records after those checks pass. Pause rollout on loss of visibility or update errors and ship a fixed build with a higher build number. Keep local backup/export available throughout. Installing a different app or uninstalling the old build does not preserve its local private container.

These are deployment and acceptance instructions. AWS, physical-device upgrades and store approval require verification in the actual accounts.
