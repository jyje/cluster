{{- define "agent.selector" -}}
app.kubernetes.io/name: agent
app.kubernetes.io/instance: {{ .root.Release.Name | quote }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{- define "agent.secret" -}}
{{- if .Values.local.enabled -}}
{{- if .Values.connectionSecret }}{{ fail "Disable local.enabled to supply connectionSecret" }}{{ end -}}
{{ .Release.Name }}-connections
{{- else -}}
{{ required "Set connectionSecret for external PostgreSQL and Redis" .Values.connectionSecret }}
{{- end -}}
{{- end -}}

{{- define "agent.database" -}}
valueFrom:
  secretKeyRef:
    name: {{ include "agent.secret" . }}
    key: DATABASE_URL
{{- end -}}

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
  value: {{ printf "%s-%s" .root.Release.Name .component | quote }}
{{- if .root.Values.otel.enabled }}
- name: OTEL_EXPORTER_OTLP_TRACES_ENDPOINT
  value: {{ printf "http://%s-otel:4318/v1/traces" .root.Release.Name | quote }}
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
