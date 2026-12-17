#!/usr/bin/env bash
# Deploy MCP Toolbox for Databases to Cloud Run backed by AlloyDB over a VPC connector.
# Usage:
#   export PROJECT_ID="your-gcp-project-id"
#   export REGION="us-west1"
#   # Optional: export PRODUCTION_MODE="true" for --no-allow-unauthenticated --ingress=internal
#   ./scripts/deploy_toolbox.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

export PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
export REGION="${REGION:-us-west1}"
VPC_NETWORK="${VPC_NETWORK:-peering-network}"
VPC_CONNECTOR="${VPC_CONNECTOR:-alloydb-connector}"
VPC_RANGE="${VPC_RANGE:-10.8.0.0/28}"
SERVICE_NAME="${SERVICE_NAME:-toolbox}"
TARGET_IMAGE="${TARGET_IMAGE:-us-central1-docker.pkg.dev/database-toolbox/toolbox/toolbox:latest}"
PRODUCTION_MODE="${PRODUCTION_MODE:-false}"

if [[ -z "${PROJECT_ID}" ]]; then
  echo "Error: PROJECT_ID is not set and no default gcloud project is configured." >&2
  exit 1
fi

echo "==> Fetching AlloyDB password from Secret Manager..."
export DB_PASSWORD="$(gcloud secrets versions access latest --secret="alloydb-password" --project="${PROJECT_ID}")"

echo "==> Rendering tools.yaml and uploading to Secret Manager (secret: tools)..."
# Substitute only ${PROJECT_ID}, ${REGION}, and ${DB_PASSWORD} so PostgreSQL $1/$2 params remain intact.
RENDERED_TOOLS="$(python3 -c '
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text()
for key in ("PROJECT_ID", "REGION", "DB_PASSWORD"):
    text = text.replace("${" + key + "}", os.environ[key])
sys.stdout.write(text)
' "${REPO_ROOT}/toolbox/tools.yaml")"
if gcloud secrets describe tools --project="${PROJECT_ID}" >/dev/null 2>&1; then
  printf '%s\n' "${RENDERED_TOOLS}" | gcloud secrets versions add tools --project="${PROJECT_ID}" --data-file=-
else
  printf '%s\n' "${RENDERED_TOOLS}" | gcloud secrets create tools --project="${PROJECT_ID}" --data-file=-
fi

echo "==> Ensuring Serverless VPC Access connector (${VPC_CONNECTOR}) exists..."
if ! gcloud compute networks vpc-access connectors describe "${VPC_CONNECTOR}" \
  --region="${REGION}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
  gcloud compute networks vpc-access connectors create "${VPC_CONNECTOR}" \
    --project="${PROJECT_ID}" \
    --region="${REGION}" \
    --network="${VPC_NETWORK}" \
    --range="${VPC_RANGE}"
fi

AUTH_FLAG="--allow-unauthenticated"
INGRESS_FLAG="--ingress=all"
if [[ "${PRODUCTION_MODE}" == "true" ]]; then
  AUTH_FLAG="--no-allow-unauthenticated"
  INGRESS_FLAG="--ingress=internal"
  echo "==> Deploying in PRODUCTION_MODE (${AUTH_FLAG}, ${INGRESS_FLAG})..."
else
  echo "==> Deploying in lab/demo mode (${AUTH_FLAG}, ${INGRESS_FLAG}). Set PRODUCTION_MODE=true for private production deployments."
fi

gcloud run deploy "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --image="${TARGET_IMAGE}" \
  --vpc-connector="${VPC_CONNECTOR}" \
  --region="${REGION}" \
  --service-account="toolbox-identity@${PROJECT_ID}.iam.gserviceaccount.com" \
  "${AUTH_FLAG}" \
  --set-secrets="/app/tools.yaml=tools:latest" \
  --args="--tools-file=/app/tools.yaml,--address=0.0.0.0,--port=8080" \
  "${INGRESS_FLAG}" \
  --min-instances=1

SERVICE_URL="$(gcloud run services describe "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --format='value(status.url)')"

echo ""
echo "Deployment complete!"
echo "Export this URL before running the ADK agent:"
echo "  export SECURE_API_URL=\"${SERVICE_URL}\""
