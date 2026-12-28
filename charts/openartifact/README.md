<!--
SPDX-FileCopyrightText: The OpenArtifact Authors
SPDX-License-Identifier: AGPL-3.0-or-later
-->

# openartifact

[![Artifact Hub](https://img.shields.io/endpoint?url=https://artifacthub.io/badge/repository/openartifact)](https://artifacthub.io/packages/helm/openartifact/openartifact)

Helm chart for [OpenArtifact](https://github.com/openartifact/openartifact), the
free-as-in-freedom artifact repository manager (Maven, npm, PyPI, Docker/OCI, Helm,
Debian, RPM, Go, Cargo, NuGet, RubyGems, Conda, Conan and more).

Requires Kubernetes 1.29+ and PostgreSQL. The full option reference with comments is
in [`values.yaml`](values.yaml); values are validated by
[`values.schema.json`](values.schema.json).

## Install

```sh
# OCI (recommended)
helm install openartifact oci://ghcr.io/openartifact/charts/openartifact \
  --namespace openartifact --create-namespace -f my-values.yaml

# Classic repository
helm repo add openartifact https://openartifact.github.io/helm-charts
helm install openartifact openartifact/openartifact \
  --namespace openartifact --create-namespace -f my-values.yaml
```

## Database

Pick one:

- **External PostgreSQL**: set `database.external.host`, `.name`, `.user` and either
  `.existingSecret` (recommended) or `.password`. `database.sslMode` defaults to `require`.
- **CloudNativePG**: with the [CloudNativePG operator](https://cloudnative-pg.io)
  installed, set `cnpg.enabled=true`. The chart creates a `Cluster` named
  `<release>-openartifact-db` and wires the generated `-app` credentials. Backups,
  replicas and PostgreSQL parameters go into `cnpg.instances` / `cnpg.extraSpec`.

Schema migrations run at startup under a Postgres advisory lock
(`config.migrateOnStart`), so several replicas can start concurrently. The server
waits up to `database.connectTimeout` (default `60s`) for the database at startup;
`database.waitForDatabase=false` makes it fail at once.

## Upgrading to 0.28.0 (OpenArtifact 0.33.0)

- Coming from chart 0.25.0 or older, follow [Upgrading to 0.26.0](#upgrading-to-0260-openartifact-0300)
  too: scale the release to zero before `helm upgrade`.
- Migrations 048 to 052 run on start. If one times out waiting for a lock, the pod stops with
  `migration failed` and Kubernetes starts it again.
- Use the new repository, tier policy and Dependency-Track settings only when every pod runs 0.33.0:
  older versions ignore them.
- `OPENARTIFACT_IMAGE_SCANNERS` (through `extraEnv`) chooses the scanners of the automatic image
  scan; the default stays `osv`.
- Chart templates and values are unchanged.
  See the [upgrade notes](https://github.com/openartifact/openartifact/blob/v0.33.0/docs/getting-started/upgrading.md#0330).

## Upgrading to 0.27.0 (OpenArtifact 0.32.0)

- Coming from chart 0.25.0 or older, follow [Upgrading to 0.26.0](#upgrading-to-0260-openartifact-0300)
  too: scale the release to zero before `helm upgrade`.
- Migrations 042 to 047 run on start and wait at most 10 s for a lock. If one times out, the pod
  stops with `migration failed` and Kubernetes starts it again.
- Switch an SSO provider to `private_key_jwt` or `federated` only when every pod runs 0.32.0:
  older versions ignore the setting and sign-in through that provider fails.
- Chart templates and values are unchanged.
  See the upgrade notes for [0.31.0](https://github.com/openartifact/openartifact/blob/v0.32.0/docs/getting-started/upgrading.md#0310)
  and [0.32.0](https://github.com/openartifact/openartifact/blob/v0.32.0/docs/getting-started/upgrading.md#0320).

## Upgrading to 0.26.0 (OpenArtifact 0.30.0)

- Do not let an old pod run beside a new one: an old process can spoil scan results. Scale the
  release to zero first (`kubectl scale deployment -l app.kubernetes.io/instance=<release> --replicas=0`),
  wait until its pods are gone, then `helm upgrade`. A `Recreate` strategy is not enough with
  `worker.enabled`: it orders the pods of one Deployment only, so a new web pod can start while
  an old worker still runs.
- Migrations 035 to 041 run on start; they are additive and wait at most 5 s for a lock.
- With a forward proxy, `OPENARTIFACT_PROXY_UPSTREAM_PROXY_HOSTS` (through `extraEnv`) limits it to
  the listed hosts and fetches every other upstream directly.
- The Collector sidecar image moves to `otel/opentelemetry-collector-contrib` 0.167.0, pinned by digest.
- New `osvMirror` values; nothing changes while `osvMirror.enabled` is false.
  See the upgrade notes for [0.29.0](https://github.com/openartifact/openartifact/blob/v0.30.0/docs/getting-started/upgrading.md#0290)
  and [0.30.0](https://github.com/openartifact/openartifact/blob/v0.30.0/docs/getting-started/upgrading.md#0300).

## Upgrading to 0.25.0 (OpenArtifact 0.28.0)

- Nothing to do: no migrations, no changed defaults and no chart template changes.
- For the `github-actions` storage backend, the new `flushTimeout` storage option (default `2m`) goes into `STORAGE_OPTIONS` through `extraEnv`.
  See the [upgrade notes](https://github.com/openartifact/openartifact/blob/v0.28.0/docs/getting-started/upgrading.md#0280).

## Upgrading to 0.24.0 (OpenArtifact 0.27.0)

- Docker clients now get a Bearer challenge at `/v2/` pointing at `<public origin>/v2/token`.
  If you customized `ingress` paths or Gateway routes, route all of `/v2/`, including `/v2/token`,
  to OpenArtifact, and keep the public `Host` and trusted `X-Forwarded-*` headers intact or set
  `baseUrl`. Anonymous pulls of public repositories work without login.
- The AI defaults changed to model `gpt-6-luna` and `ai.maxTokens` 4096 (was `gpt-4o-mini` and 1024).
  Pin the old values through `extraEnv` if you rely on them.
- New settings have no chart values; set them with `extraEnv`: `OPENARTIFACT_PROXY_UPSTREAM_ENV_PROXY`
  (proxy repositories use `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY`, default false). `workers.proxyUpstreamStallTimeout`
  is now applied; it was always 60s before.
- `storage.type=github-actions` is accepted for ephemeral CI; see the storage table.
- Migration 034 (raw proxy `retain_cached_files`) runs on start; it is additive. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/v0.27.0/docs/getting-started/upgrading.md#0270).

## Upgrading to 0.23.0 (OpenArtifact 0.26.0)

- Rename any repository named `cran`, `gitlfs`, `p2`, `pub` or `swift` before you upgrade:
  these names are now format prefixes, so such a repository is no longer reachable by its URL.
- Migrations 030 to 033 run on start; they are additive and take no long lock. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/v0.26.0/docs/getting-started/upgrading.md#0260).
- Chart templates and values are unchanged.

## Upgrading to 0.22.1 (OpenArtifact 0.25.1)

- Security fix: curation version rules on PyPI proxies hold every spelling of a release
  ([GHSA-8483-q77r-q9xm](https://github.com/openartifact/openartifact/security/advisories/GHSA-8483-q77r-q9xm)).
- No migrations. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/v0.25.1/docs/getting-started/upgrading.md#0251).
- Chart templates and values are unchanged.

## Upgrading to 0.22.0 (OpenArtifact 0.25.0)

- No migrations. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0250).
- Chart templates and values are unchanged.

## Upgrading to 0.21.0 (OpenArtifact 0.24.0)

- Migration `029` runs on start; it is additive (an index built with `CREATE INDEX CONCURRENTLY`,
  so writes are not blocked). See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0240).
- Chart templates and values are unchanged.

## Upgrading to 0.20.0 (OpenArtifact 0.23.0)

- Migration `028` runs on start; it is additive (nullable columns on `federation_units`).
- While the database cannot answer, authenticated requests get `503` with `Retry-After` instead of
  `401` or `500`; clients that treat any non-2xx as a bad credential should retry on `503`. In a
  search query, `project:` and `project_role:` are now filters. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0230).
- Chart templates and values are unchanged.

## Upgrading to 0.19.0 (OpenArtifact 0.22.0)

- Migrations `026` and `027` run on start; they are additive (`027_vex_import_validate` validates
  a widened constraint without locking writes).
- `GET /api/v1/repositories/{name}/license/scans` now pages (50 per page by default); scripts that
  read it must follow `has_more`. A custom `mcp.httpPath` set through `extraEnv` must start with `/`,
  not end with `/` and not overlap `/api`, `/repos`, `/v2`, `/federation` or `/.well-known`. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0220).
- Chart templates and values are unchanged.

## Upgrading to 0.18.0 (OpenArtifact 0.21.0)

- Migrations `020` to `025` run on start; they are additive (`021` builds one index concurrently).
- Proxy and group downloads refused by a policy now answer `403` with a JSON body
  (`code: BLOCKED_BY_POLICY`) and an `X-OA-Block-Reason` header. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0210).
- The new settings have no dedicated values; set them with `extraEnv`: `OPENARTIFACT_QUAY_API_ENABLED`
  and `OPENARTIFACT_QUAY_API_ORGANIZATIONS` (Quay-compatible API for the Konflux image-controller,
  needs the secret key), `OPENARTIFACT_PROXY_GO_SUMDB_HOSTS`. CI OIDC trust policies in
  `serviceaccount` discovery mode read the cluster's keys with the pod's own token, so they need
  `serviceAccount.automountServiceAccountToken=true`.
- Chart templates and values are otherwise unchanged.

## Upgrading to 0.17.0 (OpenArtifact 0.20.0)

- Migrations `015` to `019` run on start. `015` builds indexes concurrently, which can take a while
  on large `proxy_cache` or `package_versions` tables; allow for it in the startup probe.
- CI jobs calling the vulnerability gate now get `pass:false` for an unfinished scan or a missing
  exploit feed, and every format answers `404` for a repository of another format. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#0200).
- New optional `telemetry.frontend.enabled` / `telemetry.frontend.endpoint` render
  `OPENARTIFACT_TELEMETRY_FRONTEND_ENABLED` / `_ENDPOINT` (experimental browser telemetry, off by
  default). The Collector sidecar's traces and logs pipelines now run a `redaction/frontend`
  processor (URLs and query strings), always, as in the app's `docker/otel-collector.yaml`. With
  the sidecar enabled the exported spans and log records change accordingly; set
  `telemetry.collector.config` to keep your own pipeline. See [OpenTelemetry](#opentelemetry).
- The sidecar image is `otel/opentelemetry-collector-contrib` 0.165.0 (go-jose 4.1.6, fixes
  CVE-2026-116587).
- Nothing else changes with the new values unset.

## Upgrading to 0.16.2 (OpenArtifact 0.19.2)

- Take a database backup first if you may roll back: new and re-saved secrets are stored as `enc:v2:`,
  which earlier releases cannot read.
- `config.shutdownTimeout` must be at least `1`; the values schema now rejects `0`.
- If you use the MCP endpoint with OIDC access tokens, set `baseUrl`.
- Chart templates and values are otherwise unchanged.

## Upgrading to 0.16.1 (OpenArtifact 0.19.1)

- Fix release. Migration `014` (journal triggers for release bundles) runs on start; nothing to do.
  The chart templates and values are unchanged.

## Upgrading to 0.16.0 (OpenArtifact 0.19.0)

- Migrations `010` to `013` run on start; nothing to do. The chart templates and values are unchanged.
- Docker pushes in progress during the upgrade fail with `BLOB_UPLOAD_UNKNOWN`; the client retries them.
  Deb and RPM repositories no longer publish `.xz` indexes (gzip only).
- The image ships one binary and `oa` is a link to it, so a Job or hook that runs `oa` is unchanged.
- On `filesystem` storage the server spools uploads in `<storage.path>/spool`, on the persistent volume
  (writable with the chart's `fsGroup`; the root filesystem stays read-only).
- Two new settings are reachable through `extraEnv`: `OPENARTIFACT_REPO_STATS_INTERVAL` (repository list
  figures, default `15s`) and `DB_DOWNLOAD_COUNT_FLUSH_INTERVAL` (download counters, default `5s`).

## Upgrading to 0.15.0 (OpenArtifact 0.18.0)

- No migration needs action and the chart templates and values are unchanged.
- The `oa` CLI is rebuilt on cobra: long flags take two dashes (`--format json`), `oa repo create` requires
  `--format`, repository and project names start with a letter or digit, and extra positional arguments are
  errors. If a Job or hook of yours calls `oa`, check it against the "What you must do" list of the
  [0.18.0 upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md).
- With `MCP_ENABLED=true` the MCP server offers six more read-only tools (16 in total).

## Upgrading to 0.14.0 (OpenArtifact 0.17.0)

- Migrations `008` and `009` run on start; nothing to do. Chart templates are unchanged.
- Docker pushes now work across replicas without a shared upload volume (chunks are kept in
  the blob store). With `storage.type=oci`, `dockerUploads.dir` must still be shared by all
  replicas or you run one.
- `/healthz`, `/livez` and `/readyz` are real probes now. The new `huggingface` format
  (proxy and group) needs no chart value.

## Upgrading to 0.12.0 (OpenArtifact 0.15.0)

**Breaking: 0.15 cannot be upgraded in place.** The package tables were replaced and the
99 migrations of 0.x were squashed into one baseline; a 0.15 pod started on a 0.14 database
refuses to start (`database predates the 0.15 schema baseline`). Backups and recovery sidecars
written by 0.14 are refused, and federation protocol 2 refuses 0.14 peers. Either:

- **Fresh database** (nothing to keep): drop and recreate the database, empty the blob store
  (the content is addressed by SHA-256 and tied to the old rows; old recovery sidecars would be
  refused), then `helm upgrade`. The release rolls the pods onto the empty database and runs
  migrations `001` to `003` (the indexes of `002`/`003` are built `CONCURRENTLY`).
- **Keep the data**: install 0.15 beside 0.14 with its own empty database and copy the content and
  configuration with `oa import openartifact` and `oa import config openartifact`; see the
  [migration runbook](https://openartifact.github.io/migration/openartifact.html).

Also new in 0.15, all handled by this chart version:

- **Secrets.** `OPENARTIFACT_SECRET_KEY` and `AUTH_HMAC_KEY` are mandatory (the attestation key
  needs the secret key). The chart-managed Secret generates both once and keeps them through
  `lookup`. With `secrets.existingSecret` the Secret must hold both keys: the render fails when
  it can read the live Secret and a key is missing (`lookup` is empty under `helm template` and
  Argo CD, where this check cannot run; the pods then fail at start instead).
- **Environment values are strict.** An unparsable integer, boolean or duration now fails startup.
- **Roles.** `worker.enabled=true` runs a `web` Deployment (Service, ingress, HPA) and a `worker`
  Deployment (`<fullname>-worker`: background workers, `/health`, `/ready`, `/metrics` only; a
  scrape Service of the same name when `metrics.enabled`). A `web` process needs a worker, so the
  chart never renders `web` alone. Both share the database and the blob storage: use object
  storage or ReadWriteMany volumes. AI analysis only runs on `all` processes. The default is one
  Deployment with role `all` (`config.role`).
- **Trusted proxies.** Client IPs, forwarded URLs and the CSRF and `Secure`-cookie decisions behind
  an ingress depend on `OPENARTIFACT_TRUSTED_PROXIES`. With an Ingress or HTTPRoute and an empty
  `config.trustedProxies` the chart sets it from `ingress.trustedProxies` (the private ranges);
  narrow it to your controller's pod CIDR. Browser sessions must send `X-CSRF-Token` on every
  write (the web UI does); package clients with tokens are unaffected.
- **`baseUrl` is optional** (package-client URLs follow the request host), but SSO callbacks, the
  SAML entity ID and webhook links still derive from it.
- **Storage.** `storage.spoolPath` (spool for s3/azure/oci verification) and `storage.stagingPath`
  (OCI upload relay; mandatory and persistent with `storage.type=oci`) are mounted from the
  `storage.spool` / `storage.staging` volumes (emptyDir, or a PVC with `persistence.enabled`).
- **New settings:** `config.idleTimeout`, `config.maxHeaderBytes`, `config.argon2MaxConcurrent`,
  `gpg.bundleSigners` (a CI job that sealed a bundle with a chosen key needs a grant) and
  `federation.maxClockSkew`.
- The probes are unchanged (`/health` startup and liveness, `/ready` readiness; the worker serves
  them too). The server's own `-healthcheck` flag now verifies TLS against the server certificate;
  the chart does not use it.

## Upgrading to 0.11.0 (OpenArtifact 0.14.0)

- The upgrade from 0.10.x is plain: no values change is required. OpenArtifact 0.14.0 runs
  migrations `091` to `095` at startup (they are rolling-safe from 0.13.2). `091` drops
  `storage_backends.is_default`, which 0.12.x pods still read, so upgrade from 0.12.x through
  0.13.x first.
- By default the server now downloads the CISA KEV catalog and FIRST EPSS scores once a day
  (outbound HTTPS to `cisa.gov` and `epss.empiricalsecurity.com`); allow them in your egress
  policy or set `OPENARTIFACT_EXPLOIT_ENABLED=false`. See the
  [upgrade notes](https://openartifact.github.io/getting-started/upgrading.html).

## Upgrading to 0.10.2

- New `config.shutdownDelay` (default `10`, env `SERVER_SHUTDOWN_DELAY`) keeps a terminating
  pod serving, not ready, before it closes the listener, which removes the occasional failed
  request during rolling updates. `terminationGracePeriodSeconds` goes from `75` to `85` and
  the readiness probe from `periodSeconds: 10, failureThreshold: 3` to `3` and `2`; if you
  override these, add the delay to your grace period. The delay takes effect with
  OpenArtifact 0.13.2 or newer; older images ignore the value.

## Upgrading to 0.10.1 (OpenArtifact 0.13.1)

- Image bump only: OpenArtifact 0.13.1 has no migrations and no new settings, so a rolling
  upgrade from 0.13.0 works. See the
  [upgrade notes](https://openartifact.github.io/v0.13/getting-started/upgrading.html#_0-13-1).

## Upgrading to 0.10.0 (OpenArtifact 0.13.0)

- Migrations `087` to `090` are rolling-safe from OpenArtifact 0.12.x (chart 0.9.x): 0.12.x
  pods keep serving while new pods migrate. They add the Terraform, apk and pacman tables and
  drop the unused seeded `local` storage backend record.
- New optional `telemetry.collector.*` values run an OpenTelemetry Collector sidecar (native
  sidecar container, Kubernetes 1.29 or newer, which the chart already requires), see
  "OpenTelemetry". `pprof.enabled` and the per-signal `telemetry.otlp.traces|logs|audit`
  switches are new; nothing changes unless you set them. The OTLP egress NetworkPolicy rule now
  follows the port the exporter dials (443 for `https://`, 80 for `http://` without a port).
- OpenArtifact 0.13.0 publishes its OpenAPI document as 3.1.1 and adds the
  `workers.proxyUpstreamStallTimeout` setting (`OPENARTIFACT_PROXY_UPSTREAM_STALL_TIMEOUT`,
  default `60s`; set it through `config` or `extraEnv`).
- See the
  [upgrade notes](https://openartifact.github.io/v0.13/getting-started/upgrading.html#_0-13-0).

## Upgrading to 0.9.0 (OpenArtifact 0.12.0)

- Migration `086` drops the stored `search_tsv` columns and the RPM signing key columns.
  **A rolling upgrade must start from OpenArtifact 0.11.x** (chart 0.8.x): 0.10.x pods still
  read those columns. From 0.10.x, scale the Deployment to zero before upgrading, or step
  through chart 0.8.0 first.
- The web UI is translated into seven languages (the browser language is used; nothing to
  configure). The `annotate` permission is now enforced for artifact property writes.
- See the
  [upgrade notes](https://openartifact.github.io/v0.12/getting-started/upgrading.html#_0-12-0).

## Upgrading to 0.8.0 (OpenArtifact 0.11.0)

- Migrations `081` to `085`; rolling upgrade, 0.10.0 pods keep serving while new pods migrate.
- New `bootstrap.*` values supply the first admin password and an admin API token (see
  "First admin"). Without them nothing changes, except that a generated, printed admin
  password stops working for login after 24 hours (`OPENARTIFACT_BOOTSTRAP_GENERATED_PASSWORD_TTL`,
  `0` disables the expiry); it only affects new, empty databases.
- The web UI moved to seven areas and many URLs changed; old links redirect. The API docs
  moved from `/swagger/` to `/api/reference` (set `OPENARTIFACT_API_DOCS_ENABLED=false` through
  `extraEnv` to turn the page off). Federation blob resume settings have no chart values; use
  `extraEnv` (`OPENARTIFACT_FEDERATION_*`).
- See the
  [upgrade notes](https://openartifact.github.io/v0.11/getting-started/upgrading.html#_0-11-0).

## Upgrading to 0.7.0 (OpenArtifact 0.10.0)

- No migrations; rolling upgrade.
- New settings `branding.*` (white-label branding) and `audit.retentionDays` have no chart
  values; set them through `extraEnv` (`OPENARTIFACT_BRANDING_*`,
  `OPENARTIFACT_AUDIT_RETENTION_DAYS`). Logo files can be mounted with `extraVolumes`.
- `/manifest.webmanifest` is now generated by the server: an ingress or proxy rule that
  served it as a static file must forward it to the pod.
- Release-bundle and artifact-property routes accept non-admin tokens with repository
  permissions (for the `oa upload/bundle/promote` CI commands); admins are unaffected.
- See the
  [upgrade notes](https://openartifact.github.io/v0.10/getting-started/upgrading.html#_0-10-0).

## Upgrading to 0.6.0 (OpenArtifact 0.9.0)

- Migrations `067`–`071` and `080` are additive; rolling upgrade, no `Recreate` needed.
- The disaster-recovery journal is on by default: the first start backfills one small
  sidecar blob per package row into the blob store.
- `DELETE /api/v1/users/{id}` now deletes the account; use `PATCH {"disabled": true}` to keep it.
- Metric `path` labels changed (OCI `/v2` is split, catch-alls keep `/*`): update dashboards.
- New settings (`storage.replica`, `federation.*`, `recovery.*`, `docs.baseUrl`) have no
  chart values; set them through `extraEnv`.
- With `readOnlyRootFilesystem`, uploads above 1 MiB spool to `$TMPDIR` (the chart's `tmp`
  volume); size it for concurrent large uploads.
- See the
  [upgrade notes](https://openartifact.github.io/v0.9/getting-started/upgrading.html#_0-9-0).

## Upgrading to 0.5.0 (OpenArtifact 0.8.0)

- Migrations `054`–`065` apply at startup; no `Recreate` needed.
- New server settings (`MCP_*`, `ATTESTATION_KEY_PATH`, Dependency-Track, SSO provider
  options) have no chart values; set them through `extraEnv` or the admin API.
- See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#080).

## Upgrading to 0.4.0 (OpenArtifact 0.7.0)

- Migrations `041`, `051`, `052` and `053` are additive; a rolling upgrade from 0.6.0 is
  fine, no `Recreate` needed.
- The `scanners`, `telemetry.otlp`, `blobDeletion`, `tiering`, `dockerUploads` and `tmp`
  values are new. Unset values pass nothing, so the server defaults apply and telemetry
  and runtime scanner install stay off.
- `trivy` / `grype` scans now use a background-downloaded database in the scanner cache
  (several GB, first download after start). The chart mounts that cache as an `emptyDir`;
  see [Vulnerability scanners](#vulnerability-scanners). Scanner processes no longer inherit
  the server's environment, only `PATH`, `HOME`, proxy/CA and `TRIVY_*` / `GRYPE_*` variables.
- Deleted blob bytes are removed after `blobDeletion.grace` (server default `24h`), so
  storage usage falls a day after a delete.
- See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#070).

## Upgrading to 0.3.0 (OpenArtifact 0.6.0)

- Old and new replicas must not run side by side: migration `025` renames
  `organizations` to `projects`. With more than one replica, or object storage (which
  defaults to `RollingUpdate`), set `updateStrategy: {type: Recreate}` for this upgrade
  or scale to 0 first.
- Migration `030` creates the `pg_trgm` extension. The bundled CloudNativePG cluster
  allows it (the app user owns the database); on external PostgreSQL the user must
  own the database or the extension must exist already.
- `config.legacyApiKeyEnabled` now defaults to `false`; set it to `true` if you still use
  `secrets.apiKey`.
- See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#060).

## Upgrading to 0.2.0 (OpenArtifact 0.5.0)

- The image no longer has a shell: the `wait-for-database` init container is gone (the
  server waits itself) and `helm test` uses a pinned `curlimages/curl` image.
- Old and new replicas must not run side by side (migrations `018`, `019`, `022`).
  With more than one replica set `updateStrategy: {type: Recreate}` for this upgrade,
  or scale to 0 first. See the
  [upgrade notes](https://github.com/openartifact/openartifact/blob/main/docs/getting-started/upgrading.md#050).

## Blob storage

| `storage.type` | Required values | Credentials (`storage.credentials.*` or `existingSecret`) |
|---|---|---|
| `filesystem` (default) | `persistence.*` | – |
| `s3`, `garage`, `seaweedfs` | `storage.bucket`, `storage.region`, `storage.endpoint` for non-AWS | `accessKey`/`secretKey`, or the AWS credential chain (IRSA, Pod Identity) |
| `gcs` | `storage.gcs.bucket` | `gcsHmacKey`/`gcsHmacSecret` |
| `azure` | `storage.azure.accountName`, `.containerName` | `azureAccountKey` |
| `github-actions` | none rendered; set `STORAGE_PATH`, `STORAGE_OPTIONS`, `ACTIONS_RESULTS_URL` and `ACTIONS_RUNTIME_TOKEN_FILE` with `extraEnv` (ephemeral CI only) | runner-provided Actions runtime token, not a chart secret |
| `oci` | `storage.endpoint`, `storage.stagingPath` + `storage.staging.persistence.enabled` | `ociUsername`/`ociPassword` |

`s3`, `azure` and `oci` spool every blob to disk while verifying it: `storage.spoolPath` points that
at a dedicated volume (`storage.spool.sizeLimit` or `storage.spool.persistence`) instead of `/tmp`.
With `oci`, `storage.stagingPath` is mandatory and must be persistent (`storage.staging.persistence`),
because relayed uploads and the relay signing key live there; with several replicas it needs
`ReadWriteMany`.

`osvMirror.enabled` turns on the local OSV vulnerability mirror (`baseUrl`, `ecosystems`, `interval`,
`maxArchiveBytes`). It runs in the worker role, so with `worker.enabled` only the worker Deployment gets
its settings and volume. An archive can reach `maxArchiveBytes` (2 GiB by default) and is unpacked on
disk: set `osvMirror.tempDir.path` to mount a dedicated volume (`tempDir.sizeLimit`, or
`tempDir.persistence`) instead of using `/tmp`, and size it above `maxArchiveBytes`. With several pods a
persistent volume needs `ReadWriteMany`.

`storage.credentials.existingSecret` is loaded with `envFrom`; its keys are the
environment variable names (`STORAGE_ACCESS_KEY`, `STORAGE_SECRET_KEY`, …).

## High availability

More than one replica (`replicaCount > 1` or `autoscaling.enabled`) needs storage every
pod can mount: an object storage backend, or `persistence.accessModes: [ReadWriteMany]`.
The chart refuses to render otherwise. With a single `ReadWriteOnce` volume the
Deployment uses the `Recreate` strategy, so upgrades have a short downtime.

`worker.enabled=true` splits the server into a `web` and a `worker` Deployment (see
[Upgrading to 0.12.0](#upgrading-to-0120-openartifact-0150)); both need storage every pod can
mount, so the same rule applies. `replicaCount` and `autoscaling` then size the `web` side,
`worker.replicaCount` the workers.

Rolling updates are graceful: on SIGTERM the server answers `503` on `/ready` and keeps
serving for `config.shutdownDelay` seconds (default `10`) before it stops accepting
connections, so the Service and the ingress controller stop routing to the pod first
(the image has no shell for a `preStop` sleep). The readiness probe fails within
`periodSeconds * failureThreshold` (6 s), and `terminationGracePeriodSeconds` (default `85`)
covers delay + `config.shutdownTimeout` + the drain. If you raise either value, raise the
grace period too. This needs OpenArtifact 0.13.2 or newer; older images ignore
`SERVER_SHUTDOWN_DELAY` and stop accepting connections at once.

## Vulnerability scanners

The default `osv` scanner needs nothing. For `trivy` / `grype` either use an image built
with the `SCANNERS` build argument, or set `scanners.trivy.install=auto` /
`scanners.grype.install=auto`: the server then downloads the release it pins (versions are
not set by the chart) from `github.com` (or `scanners.downloadBaseUrl`, an https mirror
serving GitHub's release paths), verifies its checksum and runs it from
`<scanners.cache.path>/bin`.

| Value | Meaning |
|---|---|
| `scanners.cache.path` / `.sizeLimit` / `.persistence.*` | Cache of databases and installed binaries. `emptyDir` by default (re-downloaded after a restart); a PVC avoids that. Must be writable by uid 10001 (`fsGroup` already is) and not `noexec`. |
| `scanners.offline` | Never download databases; fill the cache yourself. |
| `scanners.updateInterval` | Database refresh, `0` or `>= 1h` (server default `6h`). |
| `scanners.trivy.dbRepository`, `.javaDbRepository`, `scanners.grype.dbUrl` | Database mirrors for air-gapped or proxied clusters. |
| `scanners.trivy.path`, `scanners.grype.path` | Use a binary you provide (e.g. via `extraInitContainers` + `extraVolumes`). |

With several replicas each pod downloads its own copy unless the cache is a shared
`ReadWriteMany` volume. Egress needed: `ghcr.io` and `mirror.gcr.io` (Trivy databases),
`grype.anchore.io` (Grype), and with `install=auto` `github.com` plus
`release-assets.githubusercontent.com`.

## OpenTelemetry

`telemetry.otlp.enabled=true` exports traces over OTLP (`endpoint`, `protocol`
`grpc|http`, `insecure`, `serviceName`, `sampleRatio`); `telemetry.otlp.metrics=true`
also pushes the Prometheus registry. With app 0.13.0 or newer, the per-signal switches
`telemetry.otlp.traces` (default `true`; `false` renders `OTEL_TRACES_EXPORTER=none`),
`logs` (`OTEL_LOGS_EXPORTER=otlp`) and `audit` (`OPENARTIFACT_OTLP_AUDIT=true`) select what
is exported; `logs` and `audit` start the OTLP log provider, but the app writes no records
to it yet. Collector credentials never go in values: put
`OTEL_EXPORTER_OTLP_HEADERS` (`k=v,k2=v2`, percent-encoded values) in a Secret and set
`telemetry.otlp.headersExistingSecret` (and `headersSecretKey` if the key differs). Any other
`OTEL_*` variable goes through `env` / `extraEnv`. `/metrics` is unaffected.

With `networkPolicy.egress.enabled`, the OTLP egress rule opens the port the exporter
dials: the port of a URL endpoint, else `443` for `https://` and `80` for `http://`; the port
of a `host:port` endpoint, else `4317` (grpc) or `4318` (http).
`networkPolicy.egress.otlp.port` overrides it.

### Frontend telemetry (experimental)

With app 0.20.0 or newer, `telemetry.frontend.enabled=true` renders
`OPENARTIFACT_TELEMETRY_FRONTEND_ENABLED=true`: the web UI sends browser errors, web vitals and
API client spans to a same-origin relay in the server, which forwards them as OTLP/HTTP. It needs
`telemetry.otlp.enabled=true`. The relay target (`OPENARTIFACT_TELEMETRY_FRONTEND_ENDPOINT`) is
`telemetry.frontend.endpoint` when set; else `http://localhost:4318` with
`telemetry.collector.enabled` (the sidecar); else `telemetry.otlp.endpoint`, which then has to be
OTLP/HTTP (`telemetry.otlp.protocol=http`). The chart fails to render without such a target, and
for a `telemetry.frontend.endpoint` that is not an `http(s)://` URL. The sidecar masks URLs and
query strings (`redaction/frontend`) before exporting traces and logs; without the sidecar, do it in
your own Collector.

| Value | Meaning |
|---|---|
| `telemetry.frontend.enabled` | Turn the browser telemetry on (default `false`). |
| `telemetry.frontend.endpoint` | OTLP/HTTP base URL the relay forwards to; empty = sidecar, else `telemetry.otlp.endpoint`. |

### Collector sidecar

`telemetry.collector.enabled=true` runs an [OpenTelemetry Collector
(contrib)](https://github.com/open-telemetry/opentelemetry-collector-releases) as a native
sidecar: it starts before the app and stops after it, has a liveness probe and no readiness
probe, so it never gates the app's readiness. It needs `telemetry.otlp.enabled=true` with an
empty `telemetry.otlp.endpoint`: the app then exports to `localhost:4317` (grpc) or
`http://localhost:4318` (http, per `telemetry.otlp.protocol`) and the sidecar forwards traces,
metrics and logs to `telemetry.collector.exporter.endpoint` through `memory_limiter`, `redaction/frontend` (traces and logs), `batch`
and a `file_storage` sending queue on an `emptyDir`. The queue survives container restarts,
not the loss of the pod. The NetworkPolicy egress rule is then derived from the exporter
endpoint; localhost traffic is not subject to it.

| Value | Meaning |
|---|---|
| `telemetry.collector.image.*` | Pinned `otel/opentelemetry-collector-contrib` image. |
| `telemetry.collector.resources` | Sidecar resources; `memory_limiter` uses 80% of the memory limit. |
| `telemetry.collector.exporter.endpoint` / `.protocol` / `.insecure` | Backend, `grpc` or `http`, plaintext. |
| `telemetry.collector.exporter.headersExistingSecret` / `.headersSecretKey` | Secret key holding the backend headers as a YAML or JSON map, e.g. `{"authorization": "Bearer ..."}`. `telemetry.otlp.headersExistingSecret` is not used with the sidecar. |
| `telemetry.collector.queueSizeLimit` | Size limit of the queue `emptyDir`. |
| `telemetry.collector.config` | Full Collector configuration replacing the rendered one. |
| `telemetry.collector.pprof.*` | Experimental profiles scrape, see below. |

Gateway or Operator-managed Collectors are not shipped by the chart: point
`telemetry.otlp.endpoint` at them instead.

### Profiles (experimental)

`pprof.enabled=true` serves Go's runtime profiler at `/api/v1/admin/pprof/` (admin only).
With the sidecar, `telemetry.collector.pprof.enabled=true` scrapes it every
`telemetry.collector.pprof.interval` with the contrib `pprof` receiver (CPU, heap, goroutine,
mutex, block) and sends a `profiles` pipeline to the same exporter, with the
`service.profilesSupport` feature gate on. The scrape authenticates with an admin API token
from `telemetry.collector.pprof.tokenExistingSecret` (key `tokenSecretKey`); never put it in
values. OTLP profiles is Alpha (proto `v1development`): this has no compatibility promise and
the backend must accept OTLP profiles.

## Retention, tiering and scratch space

- `blobDeletion.*` (grace, sweep interval, batch), `tiering.*` (mover switch, interval,
  batch, concurrency, bandwidth cap, read-back verification) and `backups.leaseTtl` map to
  the matching `OPENARTIFACT_*` variables; leave them empty to keep the server defaults.
  Tiers and policies themselves are managed in the admin UI/API. While the mover is on
  (the server default), `database.maxOpenConns` must be 0 or at least 4; the chart refuses
  smaller values unless `tiering.enabled=false`.
- The root filesystem is read-only; `/tmp` is an `emptyDir` (`tmp.sizeLimit`, `tmp.medium`)
  where uploads and proxy downloads are spooled. Docker/OCI blob upload chunks live in the
  blob store, so replicas need no shared volume; only `storage.type=oci` stages them under
  `dockerUploads.dir` (default `/tmp/openartifact/docker-uploads`), which must then be shared
  by all replicas (`dockerUploads.persistence.*` with ReadWriteMany) or run one replica.
  `dockerUploads.ttl` sets the idle-session lifetime.
- `config.projectsSelfCreate` lets any authenticated user create projects.

## Web UI as an installable app (PWA)

Serve OpenArtifact over HTTPS (or `localhost`) so browsers offer to install it. Your
ingress must pass `/sw.js` and `/manifest.webmanifest` through with their
`Cache-Control: no-cache` header intact (no response caching or header overrides on them).
No chart values are needed.

## Secrets

The chart-managed Secret holds `AUTH_HMAC_KEY` (OIDC/SAML state) and
`OPENARTIFACT_SECRET_KEY` (encrypts stored credentials at rest). Both are generated
on first install and reused on upgrade. The Secret is kept on `helm uninstall`
(`secrets.keepOnUninstall`); **back it up**, because losing `OPENARTIFACT_SECRET_KEY`
makes stored credentials unreadable.

OpenArtifact 0.15 requires both keys. Generation relies on Helm's `lookup`, which does not run
under `helm template`. For GitOps tools that render with `helm template` (Argo CD), create the
Secret yourself and set `secrets.existingSecret`; the chart fails the render when it can read
that Secret and `AUTH_HMAC_KEY` or `OPENARTIFACT_SECRET_KEY` is missing. It is loaded with `envFrom`, so it can also carry
`DB_PASSWORD`, `API_KEY`, `METRICS_AUTH_TOKEN`, `AI_API_KEY`,
`OPENARTIFACT_SAML_SP_CERT`/`_KEY` and any other sensitive setting.

```sh
kubectl create secret generic openartifact \
  --from-literal=AUTH_HMAC_KEY="$(openssl rand -hex 32)" \
  --from-literal=OPENARTIFACT_SECRET_KEY="$(openssl rand -hex 32)"
```

## First admin

On an empty database the server creates the user `admin`. Without configuration it
prints a random password once to the pod log, valid for 24 hours. To choose it instead,
use one of two modes (they are mutually exclusive); the Secret is mounted read-only as
files under `/etc/openartifact/bootstrap` and the server reads it through
`OPENARTIFACT_BOOTSTRAP_ADMIN_PASSWORD_FILE` (and `..._ADMIN_TOKEN_FILE`), so nothing
is printed and no password change is forced (`bootstrap.forcePasswordChange=true`
forces one).

- `bootstrap.createSecret=true`: the chart creates `<fullname>-bootstrap` (`openartifact-bootstrap` for a release named `openartifact`) with
  a random 32-character `admin-password`, generated once through `lookup` and reused on
  every upgrade (kept on `helm uninstall` like the main Secret).
- `bootstrap.existingSecret=<name>`: your own Secret with the key `admin-password`.

```sh
kubectl create secret generic openartifact-bootstrap \
  --from-literal=admin-password="$(openssl rand -base64 24)" \
  --from-literal=admin-token="oa_pat_$(openssl rand -hex 32)"
```

Set `bootstrap.adminToken.enabled=true` to also create an admin API token named
`bootstrap` from the key `admin-token` (`oa_pat_` followed by 32 to 128 characters of
`A-Za-z0-9_-`; `createSecret` generates one), so `oa apply` works on the first sync;
`bootstrap.adminToken.ttl` (for example `720h`) limits its lifetime. Read the values back
with `kubectl get secret <name> -o jsonpath='{.data.admin-password}' | base64 -d`
(`admin-token` likewise); `helm install` prints the exact command.

Notes:

- The settings only apply to an **empty** database. An existing admin is never reset
  and a token is never added later; to change a password afterwards use `cmd/resetpw`.
- `createSecret` relies on `lookup`, which returns nothing under `helm template`: Argo CD
  (and any tool that renders with `helm template`) would generate a new password on every
  render. With Argo CD use `bootstrap.existingSecret`.
- This needs an OpenArtifact release that supports the bootstrap settings (0.11.0
  or newer). Older images ignore them and print a random password instead.

## Exposure

- `ingress.*` creates an `networking.k8s.io/v1` Ingress. Artifact uploads are often
  large: raise the controller's body size limit (e.g.
  `nginx.ingress.kubernetes.io/proxy-body-size: "0"`).
- `httpRoute.*` creates a Gateway API `HTTPRoute`.
- Set `baseUrl` to the public URL (needed for SSO callbacks; package URLs otherwise follow the
  request host) and `config.trustedProxies` to the CIDR of your ingress controller. When
  `config.trustedProxies` is empty and an Ingress or HTTPRoute is enabled, the chart falls back to
  `ingress.trustedProxies`, the private ranges (`10/8`, `172.16/12`, `192.168/16`, `fc00::/7`).

## Other settings

- Any OpenArtifact environment variable can be set with `env` (plain) or
  `secrets.extra` (sensitive), e.g. `env.AI_ENABLED: "true"`, `env.MCP_ENABLED: "true"`.
- `metrics.enabled` protects `/metrics` with `METRICS_AUTH_TOKEN`;
  `metrics.serviceMonitor.enabled` creates a Prometheus Operator `ServiceMonitor` that
  authenticates with it.
- `pprof.enabled` sets `OPENARTIFACT_PPROF_ENABLED=true`: Go's runtime profiler is served at
  `/api/v1/admin/pprof/` to administrators only. Leave it off outside diagnostics.
- `gpg.enabled` mounts the signing key from `gpg.existingSecret` (`private.key`,
  optional `passphrase`).
- `networkPolicy.enabled` limits ingress to the HTTP port from `networkPolicy.from`.
  `networkPolicy.egress.enabled` also restricts egress: it then allows DNS, the
  CloudNativePG cluster, the OTLP collector (`egress.otlp`, when telemetry is on) and scanner
  downloads (`egress.scanners`, unless `scanners.offline`), plus `egress.extra`. Standard
  NetworkPolicies cannot match host names, so an empty `to` means any destination on that
  port; add the external database, object storage, upstream proxies, webhook targets and
  SSO providers to `egress.extra`.
- Webhook payload formats and license metadata need no chart settings.

## Probes

| Probe | Endpoint | Meaning |
|---|---|---|
| startup / liveness | `/health` | Process is serving (always 200, reports degraded components) |
| readiness | `/ready` | Database and object storage are reachable |

`helm test <release>` calls `/ready` through the Service. The test Pod has its own
`app.kubernetes.io/name` label, so neither the Service nor the NetworkPolicy selects it. With
`networkPolicy.from` set, add a peer matching `app.kubernetes.io/component: test` (in the
release namespace) or the test cannot reach the server.
