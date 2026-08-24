#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workflow_file="${1:-$repo_root/workflows/genera-proforma.json}"
base_url="${N8N_BASE_URL:-http://localhost:5678}"

if [[ -f "$repo_root/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$repo_root/.env"
  set +a
fi

if [[ -z "${N8N_API_KEY:-}" ]]; then
  echo "N8N_API_KEY is not set. Create one in n8n under Settings > n8n API," >&2
  echo "then export it or put it in $repo_root/.env" >&2
  exit 1
fi

if [[ ! -f "$workflow_file" ]]; then
  echo "Workflow file not found: $workflow_file" >&2
  exit 1
fi

workflow_id="$(jq -r '.id // empty' "$workflow_file")"
if [[ -z "$workflow_id" ]]; then
  echo "No \"id\" in $workflow_file, cannot tell n8n which workflow to update." >&2
  exit 1
fi

# The public API rejects every field outside this set on update, and activation
# state has to be changed through the dedicated activate/deactivate endpoints.
payload="$(jq '{name, nodes, connections, settings}' "$workflow_file")"

response="$(curl -sS -w '\n%{http_code}' -X PUT \
  "$base_url/api/v1/workflows/$workflow_id" \
  -H "X-N8N-API-KEY: $N8N_API_KEY" \
  -H 'Content-Type: application/json' \
  --data-binary "$payload")"

status="$(tail -n1 <<<"$response")"
body="$(sed '$d' <<<"$response")"

if [[ "$status" != "200" ]]; then
  echo "Update failed (HTTP $status)" >&2
  echo "$body" >&2
  exit 1
fi

echo "Updated \"$(jq -r '.name' <<<"$body")\" ($workflow_id) on $base_url"
