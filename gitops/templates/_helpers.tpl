{{/* Sync automatically, undo manual changes, and retry: a new cluster needs a few minutes. */}}
{{- define "gitops.syncPolicy" -}}
automated: { prune: true, selfHeal: true }
retry:
  limit: 10
  backoff: { duration: 10s, factor: 2, maxDuration: 2m }
{{- end }}
