# Build notes

Problems met while building this, newest first. The first four were caught by checks or by reading
the documentation, **before** they could fail for real.

## 2026-12-24: a security scan that scanned nothing

**Symptom:** `trivy config charts` passed, but its report listed no files.
**Cause:** the chart refuses to render without values such as the hostname. Trivy couldn't render
it, so it skipped it and still reported success.
**Fix:** `make lint` passes the same test values as `make chart`.
**Lesson:** a green check only means something if you know what it looked at.

## 2026-12-24: the CI plan role was missing a permission

**Symptom:** none yet. The first plan in CI would have failed with `AccessDenied`.
**Cause:** the EKS module looks up the newest node image with `ssm:GetParameter`, which our code
never mentions.
**Fix:** I listed the AWS calls of a local plan from Terraform's debug log, compared them with the
role, and added that one permission for AWS's public EKS parameters only.
**Lesson:** modules make calls you don't see. Measure them instead of guessing.

## 2026-12-24: a migration that would have waited forever

**Symptom:** none yet. The first install through Argo CD would have hung.
**Cause:** the migration was a Helm `pre-install` hook. Argo CD runs those before everything else,
including the database Secret that the migration needs.
**Fix:** sync waves: secret store, secret, migration, then the pods.
**Lesson:** Argo CD renders Helm charts but doesn't install them the way Helm does.

## 2026-12-24: a chart that is never in sync

**Symptom:** none yet. Rendering the load balancer controller's chart twice gave two different
results.
**Cause:** it creates a new certificate every time. Argo CD would see a change forever and keep
replacing the certificate.
**Fix:** Argo CD ignores those fields (`ignoreDifferences` with `RespectIgnoreDifferences`).
**Lesson:** GitOps needs charts that give the same output for the same input.

## 2026-12-23: a critical vulnerability in the base image

**Symptom:** a critical zlib issue in the default Node image, which uses Debian 12.
**Cause:** Debian won't fix it in that release.
**Fix:** the Debian 13 (`trixie`) image. npm is also removed, because the app doesn't use it at
runtime.
**Lesson:** sometimes the only fix is a different base image.
