{{- define "agent.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "agent.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := include "agent.name" . -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "agent.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- /* Immutable Deployment/Service selector labels — never add chart version here. */ -}}
{{- define "agent.selector" -}}
app.kubernetes.io/name: {{ include "agent.name" .root }}
app.kubernetes.io/instance: {{ .root.Release.Name | quote }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{- define "agent.commonLabels" -}}
helm.sh/chart: {{ include "agent.chart" . }}
app.kubernetes.io/name: {{ include "agent.name" . }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "agent.labels" -}}
{{ include "agent.commonLabels" .root }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{- define "agent.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "agent.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{- define "agent.hasExternalPostgres" -}}
{{- $pg := .Values.externalPostgres | default dict -}}
{{- if or $pg.existingSecret $pg.host -}}true{{- end -}}
{{- end -}}

{{- define "agent.hasExternalRedis" -}}
{{- $redis := .Values.externalRedis | default dict -}}
{{- if or $redis.existingSecret $redis.host -}}true{{- end -}}
{{- end -}}

{{- define "agent.buildsPostgresUrl" -}}
{{- $pg := .Values.externalPostgres | default dict -}}
{{- if and (not .Values.local.enabled) $pg.host $pg.existingSecret (not $pg.uriKey) -}}true{{- end -}}
{{- end -}}

{{- define "agent.buildsRedisUrl" -}}
{{- $redis := .Values.externalRedis | default dict -}}
{{- if and (not .Values.local.enabled) $redis.host $redis.existingSecret (not $redis.uriKey) -}}true{{- end -}}
{{- end -}}

{{- /* Build RFC 3986 percent-encoded connection URLs in Python so secret passwords
      with reserved characters (#, ?, %, @, /, :) never break URI parsers. */ -}}
{{- define "agent.buildUrlSnippet" -}}
{{- if .pgVar }}
if not os.environ.get({{ .pgVar | quote }}) and os.environ.get("AGENT_POSTGRES_HOST"):
    u = quote(os.environ.get("AGENT_POSTGRES_USER", ""), safe="")
    p = quote(os.environ.pop("AGENT_POSTGRES_PASSWORD", ""), safe="")
    h = os.environ["AGENT_POSTGRES_HOST"]
    h = f"[{h}]" if ":" in h and not h.startswith("[") else h
    port = os.environ.get("AGENT_POSTGRES_PORT", "5432")
    db = quote(os.environ.get("AGENT_POSTGRES_DB", "aegra"), safe="")
    ssl = os.environ.get("AGENT_POSTGRES_SSLMODE", "")
    q = f"?sslmode={quote(ssl, safe='')}" if ssl else ""
    os.environ[{{ .pgVar | quote }}] = f"postgresql://{u}:{p}@{h}:{port}/{db}{q}"
{{- end }}
{{- if .redis }}
if not os.environ.get("REDIS_URL") and os.environ.get("AGENT_REDIS_HOST"):
    s = os.environ.get("AGENT_REDIS_SCHEME", "redis")
    u = quote(os.environ.get("AGENT_REDIS_USER", ""), safe="")
    p = quote(os.environ.pop("AGENT_REDIS_PASSWORD", ""), safe="")
    h = os.environ["AGENT_REDIS_HOST"]
    h = f"[{h}]" if ":" in h and not h.startswith("[") else h
    port = os.environ.get("AGENT_REDIS_PORT", "6379")
    db = os.environ.get("AGENT_REDIS_DB", "0")
    os.environ["REDIS_URL"] = f"{s}://{u}:{p}@{h}:{port}/{db}"
{{- end }}
{{- end -}}

{{- define "agent.validateDatastores" -}}
{{- if .Values.local.enabled -}}
{{- if or .Values.connectionSecret (include "agent.hasExternalPostgres" .) (include "agent.hasExternalRedis" .) -}}
{{- fail "Disable local.enabled to supply externalPostgres, externalRedis or connectionSecret" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "agent.secret" -}}
{{- include "agent.validateDatastores" . -}}
{{- if .Values.local.enabled -}}
{{ include "agent.fullname" . }}-connections
{{- else -}}
{{ required "Set connectionSecret for external PostgreSQL and Redis" .Values.connectionSecret }}
{{- end -}}
{{- end -}}

{{- define "agent.databaseEnv" -}}
{{- $root := .root -}}
{{- $varName := .name -}}
{{- include "agent.validateDatastores" $root -}}
{{- if $root.Values.local.enabled -}}
- name: {{ $varName }}
  valueFrom:
    secretKeyRef:
      name: {{ include "agent.fullname" $root }}-connections
      key: DATABASE_URL
{{- else -}}
{{- $pg := $root.Values.externalPostgres | default dict -}}
{{- if and $pg.existingSecret $pg.uriKey -}}
- name: {{ $varName }}
  valueFrom:
    secretKeyRef:
      name: {{ $pg.existingSecret | quote }}
      key: {{ $pg.uriKey | quote }}
{{- else if $pg.host -}}
{{- $user := $pg.username | default "aegra" -}}
{{- $port := $pg.port | default 5432 -}}
{{- $db := $pg.database | default "aegra" -}}
{{- $query := "" -}}
{{- if $pg.sslMode -}}
{{- $query = printf "?sslmode=%s" $pg.sslMode -}}
{{- end -}}
{{- if $pg.existingSecret -}}
- name: AGENT_POSTGRES_HOST
  value: {{ $pg.host | quote }}
- name: AGENT_POSTGRES_PORT
  value: {{ $port | quote }}
- name: AGENT_POSTGRES_DB
  value: {{ $db | quote }}
{{- if $pg.sslMode }}
- name: AGENT_POSTGRES_SSLMODE
  value: {{ $pg.sslMode | quote }}
{{- end }}
{{- if $pg.usernameKey }}
- name: AGENT_POSTGRES_USER
  valueFrom:
    secretKeyRef:
      name: {{ $pg.existingSecret | quote }}
      key: {{ $pg.usernameKey | quote }}
{{- else }}
- name: AGENT_POSTGRES_USER
  value: {{ $user | quote }}
{{- end }}
- name: AGENT_POSTGRES_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $pg.existingSecret | quote }}
      key: {{ $pg.passwordKey | default "password" | quote }}
{{- else -}}
- name: {{ $varName }}
  value: {{ printf "postgresql://%s@%s:%v/%s%s" $user $pg.host $port $db $query | quote }}
{{- end -}}
{{- else if $root.Values.connectionSecret -}}
- name: {{ $varName }}
  valueFrom:
    secretKeyRef:
      name: {{ $root.Values.connectionSecret | quote }}
      key: DATABASE_URL
{{- else -}}
{{- fail "Set externalPostgres (existingSecret+uriKey or host) or connectionSecret when local.enabled is false" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "agent.redisEnv" -}}
{{- include "agent.validateDatastores" . -}}
{{- if .Values.local.enabled -}}
- name: REDIS_URL
  valueFrom:
    secretKeyRef:
      name: {{ include "agent.fullname" . }}-connections
      key: REDIS_URL
{{- else -}}
{{- $redis := .Values.externalRedis | default dict -}}
{{- if $redis.cluster }}
{{- if ne (int ($redis.database | default 0)) 0 }}
{{- fail "externalRedis.database must be 0 when externalRedis.cluster is true" }}
{{- end }}
- name: REDIS_CLUSTER_MODE
  value: "true"
{{ end -}}
{{- if and $redis.existingSecret $redis.uriKey -}}
- name: REDIS_URL
  valueFrom:
    secretKeyRef:
      name: {{ $redis.existingSecret | quote }}
      key: {{ $redis.uriKey | quote }}
{{- else if $redis.host -}}
{{- $scheme := $redis.scheme | default "redis" -}}
{{- $port := $redis.port | default 6379 -}}
{{- $db := $redis.database | default 0 -}}
{{- $user := $redis.username | default "" -}}
{{- if $redis.existingSecret -}}
- name: AGENT_REDIS_SCHEME
  value: {{ $scheme | quote }}
- name: AGENT_REDIS_HOST
  value: {{ $redis.host | quote }}
- name: AGENT_REDIS_PORT
  value: {{ $port | quote }}
- name: AGENT_REDIS_DB
  value: {{ $db | quote }}
{{- if $redis.usernameKey }}
- name: AGENT_REDIS_USER
  valueFrom:
    secretKeyRef:
      name: {{ $redis.existingSecret | quote }}
      key: {{ $redis.usernameKey | quote }}
{{- else if $user }}
- name: AGENT_REDIS_USER
  value: {{ $user | quote }}
{{- end }}
- name: AGENT_REDIS_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $redis.existingSecret | quote }}
      key: {{ $redis.passwordKey | default "password" | quote }}
{{- else if $user -}}
- name: REDIS_URL
  value: {{ printf "%s://%s@%s:%v/%v" $scheme $user $redis.host $port $db | quote }}
{{- else -}}
- name: REDIS_URL
  value: {{ printf "%s://%s:%v/%v" $scheme $redis.host $port $db | quote }}
{{- end -}}
{{- else if .Values.connectionSecret -}}
- name: REDIS_URL
  valueFrom:
    secretKeyRef:
      name: {{ .Values.connectionSecret | quote }}
      key: REDIS_URL
{{- else -}}
{{- fail "Set externalRedis (existingSecret+uriKey or host) or connectionSecret when local.enabled is false" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- /* Aegra calls the models, so only its pods get these. The generic providers read LLM_. */ -}}
{{- define "agent.llm" -}}
{{- $provider := .Values.provider -}}
{{- $prefixes := dict "openai" "OPENAI" "nim" "NVIDIA" "openrouter" "OPENROUTER" "litellm" "LITELLM" "openai-compatible" "LLM" "anthropic-compatible" "LLM" -}}
{{- if .Values.langfuse.enabled }}{{ $provider = "openai-compatible" }}{{ end -}}
{{- with get $prefixes $provider }}
{{- if not $.Values.langfuse.enabled }}
{{- $baseUrl := printf "%s_BASE_URL" . }}
{{- if $.Values.llm.baseUrl }}
- {name: {{ $baseUrl }}, value: {{ $.Values.llm.baseUrl | quote }}}
{{- else if and (has $provider (list "litellm" "openai-compatible" "anthropic-compatible")) (not (hasKey $.Values.aegra.env $baseUrl)) }}
{{- fail (printf "llm.baseUrl is required for %s" $provider) }}
{{- end }}
{{- with $.Values.llm.defaultModel }}
- {name: LLM_MODEL, value: {{ . | quote }}}
{{- end }}
{{- end }}
- {name: {{ . }}_DISCOVERY, value: {{ $.Values.llm.discovery | quote }}}
{{- with $.Values.llm.models }}
- {name: {{ get $prefixes $provider }}_MODELS, value: {{ join "," . | quote }}}
{{- end }}
{{- end }}
{{- end }}

{{- define "agent.langfuse" -}}
{{- $lf := .root.Values.langfuse -}}
{{- $secret := required "langfuse.existingSecret is required" $lf.existingSecret -}}
{{- $web := trimSuffix "/" (required "langfuse.webUrl is required" $lf.webUrl) -}}
{{- $gateway := trimSuffix "/" (required "langfuse.gatewayUrl is required" $lf.gatewayUrl) -}}
{{- $project := required "langfuse.projectId is required" $lf.projectId -}}
{{- if not (has $lf.api (list "chat-completions" "responses")) }}{{ fail "Unsupported langfuse.api" }}{{ end -}}
{{- if or (eq .component "api") (not .root.Values.otel.enabled) }}
- name: LANGFUSE_SECRET_KEY
  valueFrom:
    secretKeyRef: {name: {{ $secret }}, key: LANGFUSE_SECRET_KEY}
{{- end }}
- name: OTEL_SERVICE_NAME
  value: {{ printf "%s-%s" (include "agent.fullname" .root) .component | quote }}
{{- if .root.Values.otel.enabled }}
- name: OTEL_EXPORTER_OTLP_TRACES_ENDPOINT
  value: {{ printf "http://%s-otel:4318/v1/traces" (include "agent.fullname" .root) | quote }}
{{- else }}
- name: OTEL_EXPORTER_OTLP_TRACES_ENDPOINT
  value: {{ printf "%s/api/public/otel/v1/traces" $web | quote }}
- name: OTEL_EXPORTER_OTLP_TRACES_HEADERS
  value: {{ printf "Authorization=Bearer%%20$(LANGFUSE_SECRET_KEY),langfuse-project-id=%s,x-langfuse-ingestion-version=4" $project | quote }}
{{- end }}
- {name: AGENT_FORWARD_TRACE_CONTEXT, value: "1"}
{{- if eq .component "api" }}
- name: LANGFUSE_BASE_URL
  value: {{ $web | quote }}
- name: LANGFUSE_PUBLIC_KEY
  valueFrom:
    secretKeyRef: {name: {{ $secret }}, key: LANGFUSE_PUBLIC_KEY}
{{- else }}
- {name: LLM_PROVIDER, value: openai-compatible}
- name: LLM_BASE_URL
  value: {{ printf "%s/openai/v1" $gateway | quote }}
- name: LLM_OPENAI_API
  value: {{ $lf.api | quote }}
- name: LLM_MODEL
  value: {{ required "langfuse.model is required" $lf.model | quote }}
- name: LLM_API_KEY
  valueFrom:
    secretKeyRef: {name: {{ $secret }}, key: LANGFUSE_GATEWAY_KEY}
{{- end }}
{{- end }}
