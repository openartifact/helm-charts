{{/*
SPDX-FileCopyrightText: The OpenArtifact Authors
SPDX-License-Identifier: AGPL-3.0-or-later
*/}}

{{- define "openartifact.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "openartifact.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "openartifact.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "openartifact.selectorLabels" -}}
app.kubernetes.io/name: {{ include "openartifact.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "openartifact.labels" -}}
helm.sh/chart: {{ include "openartifact.chart" . }}
{{ include "openartifact.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: openartifact
{{- end }}

{{- /* Pods of the worker Deployment: a name label of their own keeps them out of the Service selector. */}}
{{- define "openartifact.workerSelectorLabels" -}}
app.kubernetes.io/name: {{ include "openartifact.name" . }}-worker
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "openartifact.workerLabels" -}}
helm.sh/chart: {{ include "openartifact.chart" . }}
{{ include "openartifact.workerSelectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: openartifact
{{- end }}

{{- /* The helm test Pod: a name label of its own keeps it out of the NetworkPolicy (its egress rules would drop the request to the Service) and out of the Service selector. */}}
{{- define "openartifact.testLabels" -}}
helm.sh/chart: {{ include "openartifact.chart" . }}
app.kubernetes.io/name: {{ include "openartifact.name" . }}-test
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: openartifact
app.kubernetes.io/component: test
{{- end }}

{{/* OPENARTIFACT_ROLE of a Deployment: web/worker when the roles are split, else config.role. */}}
{{- define "openartifact.role" -}}
{{- if .root.Values.worker.enabled }}{{ ternary "worker" "web" .worker }}{{ else }}{{ .root.Values.config.role }}{{ end }}
{{- end }}

{{/*
CIDRs whose X-Forwarded-* headers are trusted, as a YAML list: config.trustedProxies, else (when
the chart exposes the server through an Ingress or an HTTPRoute) ingress.trustedProxies.
*/}}
{{- define "openartifact.trustedProxies" -}}
{{- if .Values.config.trustedProxies }}
{{- toYaml .Values.config.trustedProxies }}
{{- else if or .Values.ingress.enabled .Values.httpRoute.enabled }}
{{- toYaml .Values.ingress.trustedProxies }}
{{- else }}
{{- "[]" }}
{{- end }}
{{- end }}

{{- define "openartifact.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "openartifact.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "openartifact.image" -}}
{{- $repo := printf "%s/%s" .Values.image.registry .Values.image.repository | trimPrefix "/" }}
{{- if .Values.image.digest }}
{{- printf "%s@%s" $repo .Values.image.digest }}
{{- else }}
{{- printf "%s:%s" $repo (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}
{{- end }}

{{- define "openartifact.collectorImage" -}}
{{- $img := .Values.telemetry.collector.image }}
{{- $repo := printf "%s/%s" $img.registry $img.repository | trimPrefix "/" }}
{{- if $img.digest }}
{{- printf "%s@%s" $repo $img.digest }}
{{- else }}
{{- printf "%s:%s" $repo $img.tag }}
{{- end }}
{{- end }}

{{/* Collector sidecar configuration: telemetry.collector.config verbatim, else the rendered default. */}}
{{- define "openartifact.collectorConfig" -}}
{{- $c := .Values.telemetry.collector }}
{{- if $c.config }}
{{- toYaml $c.config }}
{{- else }}
{{- $exporter := ternary "otlp_http" "otlp_grpc" (hasPrefix "http" $c.exporter.protocol) }}
{{- $pipelines := list "traces" "metrics" "logs" }}
{{- $endpoint := $c.exporter.endpoint }}
{{- if and $endpoint (eq $exporter "otlp_grpc") }}
{{- /* otlp_grpc needs host:port; keep the scheme (TLS choice) and add the port the URL implies. */}}
{{- $host := regexReplaceAll "^(https?://)?([^/?#]*).*$" $endpoint "${2}" }}
{{- $host = regexReplaceAll ":[0-9]+$" $host "" }}
{{- $endpoint = printf "%s%s:%s" (regexFind "^https?://" $endpoint) $host (include "openartifact.otlpPort" $c.exporter) }}
{{- end }}
{{- $profileTypes := list "profile?seconds=10" "heap" "goroutine" "mutex" "block" }}
extensions:
  health_check:
    endpoint: 0.0.0.0:13133
  file_storage:
    directory: /var/lib/otelcol/file_storage
    create_directory: true
receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 127.0.0.1:4317
      http:
        endpoint: 127.0.0.1:4318
  {{- if $c.pprof.enabled }}
  {{- range $profileTypes }}
  pprof/{{ regexReplaceAll "\\?.*" . "" }}:
    remote:
      endpoint: http://127.0.0.1:8080/api/v1/admin/pprof/{{ . }}
      collection_interval: {{ $c.pprof.interval }}
      headers:
        Authorization: "Bearer ${env:PPROF_TOKEN}"
  {{- end }}
  {{- end }}
processors:
  memory_limiter:
    check_interval: 1s
    limit_percentage: 80
    spike_limit_percentage: 25
  batch: {}
  # Masks what the browser can put into error events and spans: URLs, and query strings in
  # messages and stack traces. Copied from the app's docker/otel-collector.yaml; it applies to
  # the server's own traces and logs too.
  redaction/frontend:
    allow_all_keys: true
    blocked_key_patterns:
      - '^url\.(full|path|query)$'
      - '^browser\.document\.url\.'
    blocked_values:
      - '[?&][^=&\s]+=[^&\s)]*'
    summary: silent
exporters:
  {{ $exporter }}:
    endpoint: {{ $endpoint | quote }}
    {{- if $c.exporter.insecure }}
    tls:
      insecure: true
    {{- end }}
    {{- if $c.exporter.headersExistingSecret }}
    headers: ${env:OTLP_EXPORTER_HEADERS}
    {{- end }}
    sending_queue:
      storage: file_storage
service:
  extensions: [health_check, file_storage]
  pipelines:
    {{- range $pipelines }}
    {{ . }}:
      receivers: [otlp]
      processors: [memory_limiter, {{ if has . (list "traces" "logs") }}redaction/frontend, {{ end }}batch]
      exporters: [{{ $exporter }}]
    {{- end }}
    {{- if $c.pprof.enabled }}
    profiles:
      receivers:
        {{- range $profileTypes }}
        - pprof/{{ regexReplaceAll "\\?.*" . "" }}
        {{- end }}
      # The batch processor does not support profiles.
      processors: [memory_limiter]
      exporters: [{{ $exporter }}]
    {{- end }}
{{- end }}
{{- end }}

{{/* Name of the Secret holding application secrets (envFrom). */}}
{{- define "openartifact.secretName" -}}
{{- default (include "openartifact.fullname" .) .Values.secrets.existingSecret }}
{{- end }}

{{- /* Secret holding the bootstrap admin password (and token) files. */}}
{{- define "openartifact.bootstrapSecretName" -}}
{{- default (printf "%s-bootstrap" (include "openartifact.fullname" .)) .Values.bootstrap.existingSecret }}
{{- end }}

{{- define "openartifact.bootstrapEnabled" -}}
{{- if or .Values.bootstrap.existingSecret .Values.bootstrap.createSecret }}true{{- end }}
{{- end }}

{{- define "openartifact.storageSecretName" -}}
{{- default (printf "%s-storage" (include "openartifact.fullname" .)) .Values.storage.credentials.existingSecret }}
{{- end }}

{{- define "openartifact.storageCredentials" -}}
{{- $c := .Values.storage.credentials }}
{{- $m := dict }}
{{- with $c.accessKey }}{{ $_ := set $m "STORAGE_ACCESS_KEY" . }}{{ end }}
{{- with $c.secretKey }}{{ $_ := set $m "STORAGE_SECRET_KEY" . }}{{ end }}
{{- with $c.gcsHmacKey }}{{ $_ := set $m "OPENARTIFACT_GCS_HMAC_KEY" . }}{{ end }}
{{- with $c.gcsHmacSecret }}{{ $_ := set $m "OPENARTIFACT_GCS_HMAC_SECRET" . }}{{ end }}
{{- with $c.azureAccountKey }}{{ $_ := set $m "OPENARTIFACT_AZURE_ACCOUNT_KEY" . }}{{ end }}
{{- with $c.ociUsername }}{{ $_ := set $m "STORAGE_OCI_USERNAME" . }}{{ end }}
{{- with $c.ociPassword }}{{ $_ := set $m "STORAGE_OCI_PASSWORD" . }}{{ end }}
{{- toYaml $m }}
{{- end }}

{{- define "openartifact.cnpgClusterName" -}}
{{- printf "%s-db" (include "openartifact.fullname" .) | trunc 50 | trimSuffix "-" }}
{{- end }}

{{- define "openartifact.dbHost" -}}
{{- if .Values.cnpg.enabled }}
{{- printf "%s-rw" (include "openartifact.cnpgClusterName" .) }}
{{- else }}
{{- required "database.external.host is required unless cnpg.enabled=true" .Values.database.external.host }}
{{- end }}
{{- end }}

{{- define "openartifact.dbPort" -}}
{{- if .Values.cnpg.enabled }}5432{{ else }}{{ .Values.database.external.port }}{{ end }}
{{- end }}

{{- define "openartifact.filesystemStorage" -}}
{{- if or (eq .Values.storage.type "filesystem") (eq .Values.storage.type "") }}true{{ end }}
{{- end }}

{{/* True for a Deployment that runs the background workers (the OSV mirror among them): every role but web. */}}
{{- define "openartifact.runsOsvMirror" -}}
{{- if ne (include "openartifact.role" .) "web" }}true{{ end }}
{{- end }}

{{/* True when a mounted volume (blobs, backups, scanner cache or docker uploads) cannot be shared between pods. */}}
{{- define "openartifact.singleWriterVolume" -}}
{{- if and (include "openartifact.filesystemStorage" .) .Values.persistence.enabled (not (has "ReadWriteMany" .Values.persistence.accessModes)) }}true
{{- else if and .Values.backups.persistence.enabled (not (has "ReadWriteMany" .Values.backups.persistence.accessModes)) }}true
{{- else if and .Values.scanners.cache.persistence.enabled (not (has "ReadWriteMany" .Values.scanners.cache.persistence.accessModes)) }}true
{{- else if and .Values.dockerUploads.dir .Values.dockerUploads.persistence.enabled (not (has "ReadWriteMany" .Values.dockerUploads.persistence.accessModes)) }}true
{{- else if and .Values.storage.spoolPath .Values.storage.spool.persistence.enabled (not (has "ReadWriteMany" .Values.storage.spool.persistence.accessModes)) }}true
{{- else if and .Values.osvMirror.enabled .Values.osvMirror.tempDir.path .Values.osvMirror.tempDir.persistence.enabled (not (has "ReadWriteMany" .Values.osvMirror.tempDir.persistence.accessModes)) }}true
{{- else if and .Values.storage.stagingPath .Values.storage.staging.persistence.enabled (not (has "ReadWriteMany" .Values.storage.staging.persistence.accessModes)) }}true
{{- end }}
{{- end }}

{{/*
TCP port the OTLP exporter dials for an endpoint. Takes a dict with endpoint and protocol.
URL endpoint: its port, else 443 for https:// and 80 for http://. host[:port]: its port, else
4318 for http(/protobuf) and 4317 for grpc.
*/}}
{{- define "openartifact.otlpPort" -}}
{{- $ep := .endpoint | default "" }}
{{- $port := ternary 4318 4317 (hasPrefix "http" (.protocol | default "")) }}
{{- if regexMatch "^https?://" $ep }}
{{- $hostPort := regexReplaceAll "^https?://([^/?#]*).*$" $ep "${1}" }}
{{- $port = ternary 443 80 (hasPrefix "https://" $ep) }}
{{- with regexFind ":[0-9]+$" $hostPort | trimPrefix ":" }}{{ $port = int . }}{{ end }}
{{- else }}
{{- with regexFind ":[0-9]+$" (trimSuffix "/" $ep) | trimPrefix ":" }}{{ $port = int . }}{{ end }}
{{- end }}
{{- $port }}
{{- end }}

{{/*
OTLP/HTTP base URL the frontend telemetry relay forwards to (OPENARTIFACT_TELEMETRY_FRONTEND_ENDPOINT):
telemetry.frontend.endpoint, else the sidecar on localhost, else empty (the app then uses telemetry.otlp.endpoint).
*/}}
{{- define "openartifact.frontendEndpoint" -}}
{{- $t := .Values.telemetry }}
{{- if $t.frontend.endpoint }}{{ $t.frontend.endpoint }}
{{- else if $t.collector.enabled }}http://localhost:4318
{{- end }}
{{- end }}

{{- define "openartifact.validate" -}}
{{- $multi := or .Values.autoscaling.enabled .Values.worker.enabled (gt (int .Values.replicaCount) 1) }}
{{- if and $multi (include "openartifact.filesystemStorage" .) (not .Values.persistence.enabled) }}
{{- fail "filesystem storage with more than one replica needs persistence.enabled=true and a ReadWriteMany volume, or an object storage backend" }}
{{- end }}
{{- if and $multi (include "openartifact.singleWriterVolume" .) }}
{{- fail "more than one pod (replicas, or worker.enabled) needs ReadWriteMany in the accessModes of every enabled persistence volume (persistence, backups.persistence, scanners.cache.persistence, dockerUploads.persistence, storage.spool.persistence, storage.staging.persistence, osvMirror.tempDir.persistence), or an object storage backend (and emptyDir for the others)" }}
{{- end }}
{{- if not (has .Values.config.role (list "all" "web" "worker")) }}
{{- fail "config.role must be all, web or worker" }}
{{- end }}
{{- if and .Values.worker.enabled (ne .Values.config.role "all") }}
{{- fail "worker.enabled runs the web and worker Deployments itself: leave config.role at all" }}
{{- end }}
{{- if and .Values.config.trustedProxies (not (kindIs "slice" .Values.config.trustedProxies)) }}
{{- fail "config.trustedProxies must be a list of CIDRs" }}
{{- end }}
{{- /* OpenArtifact 0.15 needs both keys. The chart-managed Secret always generates them; an existing Secret is checked when it can be read (lookup is empty under helm template and Argo CD). */}}
{{- if .Values.secrets.existingSecret }}
{{- $existing := lookup "v1" "Secret" .Release.Namespace .Values.secrets.existingSecret }}
{{- if $existing }}
{{- $keys := $existing.data | default dict }}
{{- range $k := list "AUTH_HMAC_KEY" "OPENARTIFACT_SECRET_KEY" }}
{{- if not (hasKey $keys $k) }}
{{- fail (printf "secrets.existingSecret %q has no %s key: OpenArtifact 0.15 needs AUTH_HMAC_KEY and OPENARTIFACT_SECRET_KEY (generate each with `openssl rand -hex 32` and keep them stable)" $.Values.secrets.existingSecret $k) }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}
{{- if and .Values.secrets.encryptionKey (lt (len .Values.secrets.encryptionKey) 16) }}
{{- fail "secrets.encryptionKey must be at least 16 bytes" }}
{{- end }}
{{- if and (eq .Values.storage.type "oci") (not .Values.storage.stagingPath) }}
{{- fail "storage.type=oci requires storage.stagingPath (a persistent directory for relayed uploads and the relay signing key)" }}
{{- end }}
{{- if and (eq .Values.storage.type "oci") (not .Values.storage.staging.persistence.enabled) }}
{{- fail "storage.type=oci requires storage.staging.persistence.enabled=true: the staging directory holds the relay signing key and must survive restarts and be shared by replicas" }}
{{- end }}
{{- if and .Values.storage.staging.persistence.enabled (not .Values.storage.stagingPath) }}
{{- fail "storage.staging.persistence.enabled requires storage.stagingPath" }}
{{- end }}
{{- if and .Values.storage.spool.persistence.enabled (not .Values.storage.spoolPath) }}
{{- fail "storage.spool.persistence.enabled requires storage.spoolPath" }}
{{- end }}
{{- if and .Values.osvMirror.tempDir.persistence.enabled (not .Values.osvMirror.tempDir.path) }}
{{- fail "osvMirror.tempDir.persistence.enabled requires osvMirror.tempDir.path" }}
{{- end }}
{{- if and .Values.osvMirror.tempDir.path (not .Values.osvMirror.enabled) }}
{{- fail "osvMirror.tempDir.path requires osvMirror.enabled=true" }}
{{- end }}
{{- if and .Values.secrets.existingSecret .Values.database.external.password (not .Values.cnpg.enabled) }}
{{- fail "database.external.password is stored in the chart-managed Secret; with secrets.existingSecret put DB_PASSWORD there or use database.external.existingSecret" }}
{{- end }}
{{- if and .Values.bootstrap.existingSecret .Values.bootstrap.createSecret }}
{{- fail "bootstrap.existingSecret and bootstrap.createSecret are mutually exclusive" }}
{{- end }}
{{- if and .Values.bootstrap.adminToken.enabled (not (include "openartifact.bootstrapEnabled" .)) }}
{{- fail "bootstrap.adminToken.enabled requires bootstrap.existingSecret (with an admin-token key) or bootstrap.createSecret=true" }}
{{- end }}
{{- if and .Values.bootstrap.adminToken.ttl (not .Values.bootstrap.adminToken.enabled) }}
{{- fail "bootstrap.adminToken.ttl requires bootstrap.adminToken.enabled=true" }}
{{- end }}
{{- if and .Values.gpg.enabled (not .Values.gpg.existingSecret) }}
{{- fail "gpg.enabled requires gpg.existingSecret" }}
{{- end }}
{{- if and (kindIs "bool" .Values.tiering.enabled) .Values.tiering.enabled (gt (int .Values.database.maxOpenConns) 0) (lt (int .Values.database.maxOpenConns) 4) }}
{{- fail "database.maxOpenConns must be 0 or at least 4 while tiering.enabled=true (the tier mover pins connections)" }}
{{- end }}
{{- if and (not (kindIs "bool" .Values.tiering.enabled)) (gt (int .Values.database.maxOpenConns) 0) (lt (int .Values.database.maxOpenConns) 4) }}
{{- fail "database.maxOpenConns must be 0 or at least 4 unless tiering.enabled=false (the tier mover is on by default and pins connections)" }}
{{- end }}
{{- if and .Values.dockerUploads.persistence.enabled (not .Values.dockerUploads.dir) }}
{{- fail "dockerUploads.persistence.enabled requires dockerUploads.dir" }}
{{- end }}
{{- if and .Values.telemetry.otlp.headersExistingSecret (not .Values.telemetry.otlp.enabled) }}
{{- fail "telemetry.otlp.headersExistingSecret requires telemetry.otlp.enabled=true" }}
{{- end }}
{{- with .Values.telemetry.frontend }}
{{- if .enabled }}
{{- if not $.Values.telemetry.otlp.enabled }}
{{- fail "telemetry.frontend.enabled requires telemetry.otlp.enabled=true" }}
{{- end }}
{{- if and .endpoint (not (regexMatch "^https?://[^/?#]+[^?#]*$" .endpoint)) }}
{{- fail "telemetry.frontend.endpoint must be an http(s) URL without query or fragment" }}
{{- end }}
{{- if and (not (include "openartifact.frontendEndpoint" $)) (or (not (hasPrefix "http" ($.Values.telemetry.otlp.protocol | default ""))) (not $.Values.telemetry.otlp.endpoint)) }}
{{- fail "telemetry.frontend.enabled needs an OTLP/HTTP target: set telemetry.frontend.endpoint, enable telemetry.collector, or use telemetry.otlp.protocol=http with telemetry.otlp.endpoint" }}
{{- end }}
{{- end }}
{{- end }}
{{- with .Values.telemetry.collector }}
{{- if .enabled }}
{{- if not $.Values.telemetry.otlp.enabled }}
{{- fail "telemetry.collector.enabled requires telemetry.otlp.enabled=true" }}
{{- end }}
{{- if $.Values.telemetry.otlp.endpoint }}
{{- fail "telemetry.collector.enabled exports the app to the sidecar on localhost: leave telemetry.otlp.endpoint empty and set telemetry.collector.exporter.endpoint" }}
{{- end }}
{{- if and (not .exporter.endpoint) (not .config) }}
{{- fail "telemetry.collector.enabled requires telemetry.collector.exporter.endpoint (or a full telemetry.collector.config)" }}
{{- end }}
{{- if and (eq .exporter.protocol "http") .exporter.endpoint (not (regexMatch "^https?://" .exporter.endpoint)) }}
{{- fail "telemetry.collector.exporter.protocol=http needs an http(s):// URL in telemetry.collector.exporter.endpoint" }}
{{- end }}
{{- end }}
{{- if .pprof.enabled }}
{{- if not .enabled }}
{{- fail "telemetry.collector.pprof.enabled requires telemetry.collector.enabled=true" }}
{{- end }}
{{- if not $.Values.pprof.enabled }}
{{- fail "telemetry.collector.pprof.enabled requires pprof.enabled=true" }}
{{- end }}
{{- if not .pprof.tokenExistingSecret }}
{{- fail "telemetry.collector.pprof.enabled requires telemetry.collector.pprof.tokenExistingSecret (an admin API token)" }}
{{- end }}
{{- end }}
{{- end }}
{{- if and .Values.metrics.serviceMonitor.enabled (not .Values.metrics.enabled) }}
{{- fail "metrics.serviceMonitor.enabled requires metrics.enabled=true" }}
{{- end }}
{{- end }}
