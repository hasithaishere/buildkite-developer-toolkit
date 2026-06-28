#!/bin/bash
# Dynamic pipeline generator. Reference it from a lean .buildkite/pipeline.yml:
#
#   steps:
#     - label: ":pipeline: upload"
#       command: ".buildkite/pipeline.sh | buildkite-agent pipeline upload"
#
# It prints YAML to stdout. `pipeline upload` (no file arg) reads stdin.
set -euo pipefail

# Example: build a step per service that changed since the merge base.
# Adjust the discovery logic to your repo (here: top-level dirs under services/).
emit_step() {
  local service="$1"
  cat <<YAML
  - label: ":package: ${service}"
    key: "build-${service}"
    command: "make -C services/${service} ci"
    agents:
      queue: "default"
YAML
}

echo "steps:"

changed_services() {
  # Compare against the default branch's merge base when available.
  local base="${BUILDKITE_PULL_REQUEST_BASE_BRANCH:-main}"
  if git rev-parse --verify "origin/${base}" >/dev/null 2>&1; then
    git diff --name-only "origin/${base}...HEAD" -- services/ \
      | awk -F/ 'NF>1 {print $2}' | sort -u
  else
    # Fallback: every service.
    find services -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort
  fi
}

mapfile -t services < <(changed_services)
if [[ ${#services[@]} -eq 0 ]]; then
  # Always emit at least a no-op so the build doesn't error on empty upload.
  echo "  - label: \":zzz: no services changed\""
  echo "    command: \"echo 'nothing to do'\""
  exit 0
fi

for s in "${services[@]}"; do
  emit_step "$s"
done

# Add a gate that depends on all generated build steps.
echo "  - wait"
echo "  - label: \":white_check_mark: all services built\""
echo "    command: \"echo done\""
