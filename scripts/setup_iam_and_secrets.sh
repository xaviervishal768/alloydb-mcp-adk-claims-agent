#!/usr/bin/env bash
# Configure least-privilege IAM roles and Secret Manager for AlloyDB + MCP Toolbox.
# Usage:
#   export PROJECT_ID="your-gcp-project-id"
#   export DB_PASSWORD="your-alloydb-postgres-password"
#   ./scripts/setup_iam_and_secrets.sh

set -euo pipefail

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
if [[ -z "${PROJECT_ID}" ]]; then
  echo "Error: PROJECT_ID is not set and no default gcloud project is configured." >&2
  exit 1
fi

if [[ -z "${DB_PASSWORD:-}" ]]; then
  echo "Error: Set DB_PASSWORD before running this script (avoid committing passwords)." >&2
  exit 1
fi

PROJECT_NUMBER="$(gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)')"
ALLOYDB_SA="service-${PROJECT_NUMBER}@gcp-sa-alloydb.iam.gserviceaccount.com"
TOOLBOX_SA="toolbox-identity@${PROJECT_ID}.iam.gserviceaccount.com"
CURRENT_USER="$(gcloud config get-value account)"

echo "==> Granting Vertex AI User role to AlloyDB service account (${ALLOYDB_SA})..."
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${ALLOYDB_SA}" \
  --role="roles/aiplatform.user" \
  --condition=None

echo "==> Creating or verifying MCP Toolbox service account (${TOOLBOX_SA})..."
gcloud iam service-accounts describe "${TOOLBOX_SA}" --project="${PROJECT_ID}" >/dev/null 2>&1 || \
  gcloud iam service-accounts create toolbox-identity \
    --project="${PROJECT_ID}" \
    --display-name="MCP Toolbox Service"

echo "==> Granting least-privilege roles to ${TOOLBOX_SA}..."
for role in \
  roles/secretmanager.secretAccessor \
  roles/alloydb.client \
  roles/serviceusage.serviceUsageConsumer; do
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${TOOLBOX_SA}" \
    --role="${role}" \
    --condition=None
done

echo "==> Granting Service Account User role to ${CURRENT_USER}..."
gcloud iam service-accounts add-iam-policy-binding "${TOOLBOX_SA}" \
  --project="${PROJECT_ID}" \
  --member="user:${CURRENT_USER}" \
  --role="roles/iam.serviceAccountUser"

echo "==> Storing AlloyDB password in Secret Manager (secret: alloydb-password)..."
if gcloud secrets describe alloydb-password --project="${PROJECT_ID}" >/dev/null 2>&1; then
  printf '%s' "${DB_PASSWORD}" | gcloud secrets versions add alloydb-password --project="${PROJECT_ID}" --data-file=-
else
  printf '%s' "${DB_PASSWORD}" | gcloud secrets create alloydb-password --project="${PROJECT_ID}" --data-file=-
fi

echo "Done. IAM bindings and Secret Manager secret 'alloydb-password' are configured."
