{{/* Shared pieces, so web, worker and migrate can't drift apart. */}}

{{/* Labels for one component. Call with (dict "root" $ "component" "web"). */}}
{{- define "app.selector" -}}
app.kubernetes.io/name: {{ .root.Chart.Name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/* Pod settings. They meet the "restricted" Pod Security Standard with the block below. */}}
{{- define "app.pod" -}}
# The app never calls the Kubernetes API, so don't hand it a token for it.
automountServiceAccountToken: false
securityContext:
  runAsNonRoot: true
  seccompProfile: { type: RuntimeDefault }
{{- end }}

{{/* Container settings. */}}
{{- define "app.container" -}}
image: "{{ required "image.repository is required" .Values.image.repository }}:{{ required "image.tag is required" .Values.image.tag }}"
securityContext:
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities: { drop: [ALL] }
env:
  - name: DATABASE_URL
    valueFrom:
      secretKeyRef: { name: {{ .Values.database.secretName }}, key: DATABASE_URL }
  {{- with .Values.database.caFile }}
  - name: DATABASE_CA_FILE
    value: {{ . }}
  {{- end }}
{{- end }}
