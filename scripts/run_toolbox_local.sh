#!/usr/bin/env bash
# Download and run the MCP Toolbox for Databases binary locally for development/testing.
# Requires PROJECT_ID, REGION (default: us-west1), and DB_PASSWORD (or Secret Manager access).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOCAL_DIR="${REPO_ROOT}/.local"
TOOLBOX_BIN="${LOCAL_DIR}/toolbox"
TOOLBOX_VERSION="${TOOLBOX_VERSION:-0.12.0}"
PORT="${PORT:-8080}"

export PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
export REGION="${REGION:-us-west1}"

if [[ -z "${PROJECT_ID}" ]]; then
  echo "Error: PROJECT_ID is not set." >&2
  exit 1
fi

if [[ -z "${DB_PASSWORD:-}" ]]; then
  export DB_PASSWORD="$(gcloud secrets versions access latest --secret="alloydb-password" --project="${PROJECT_ID}")"
fi

mkdir -p "${LOCAL_DIR}"
if [[ ! -x "${TOOLBOX_BIN}" ]]; then
  echo "==> Downloading MCP Toolbox v${TOOLBOX_VERSION}..."
  curl -fsSL "https://storage.googleapis.com/genai-toolbox/v${TOOLBOX_VERSION}/linux/amd64/toolbox" -o "${TOOLBOX_BIN}"
  chmod +x "${TOOLBOX_BIN}"
fi

RENDERED_FILE="${LOCAL_DIR}/tools.rendered.yaml"
trap 'rm -f "${RENDERED_FILE}"' EXIT
python3 -c '
import os, pathlib, sys
text = pathlib.Path(sys.argv[1]).read_text()
for key in ("PROJECT_ID", "REGION", "DB_PASSWORD"):
    text = text.replace("${" + key + "}", os.environ[key])
pathlib.Path(sys.argv[2]).write_text(text)
' "${REPO_ROOT}/toolbox/tools.yaml" "${RENDERED_FILE}"

echo "==> Starting local MCP Toolbox server on http://127.0.0.1:${PORT}..."
"${TOOLBOX_BIN}" --tools-file "${RENDERED_FILE}" --port="${PORT}"
