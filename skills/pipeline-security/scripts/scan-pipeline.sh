#!/usr/bin/env bash
# Security scanner for Buildkite pipeline / CI-CD configuration.
# Static checks over pipeline YAML + drives gitleaks when installed.
#
# Usage: scan-pipeline.sh [path] [--no-fail]
#   path: a pipeline file or a repo dir (default: .)
#   exits non-zero if any HIGH finding is present (unless --no-fail).
set -uo pipefail

TARGET="."
NO_FAIL=0
for a in "$@"; do
  case "$a" in
    --no-fail) NO_FAIL=1 ;;
    -*) echo "unknown flag: $a" >&2; exit 2 ;;
    *) TARGET="$a" ;;
  esac
done

HIGH=0; MED=0; LOW=0
finding() {
  case "$1" in HIGH) HIGH=$((HIGH+1));; MED) MED=$((MED+1));; LOW) LOW=$((LOW+1));; esac
  printf '  %-4s [%s] %s%s\n' "$1" "$2" "$3" "${4:+  -> $4}"
}

# Collect YAML files to inspect (exclude .git).
if [[ -f "$TARGET" ]]; then
  FILES=("$TARGET"); ROOT="$(dirname "$TARGET")"
else
  ROOT="$TARGET"
  mapfile -t FILES < <(find "$TARGET" -path '*/.git/*' -prune -o \
    \( -name '*.yml' -o -name '*.yaml' \) -type f -print 2>/dev/null | sort)
fi

grepf() { # <severity> <id> <message> <regex>
  ((${#FILES[@]})) || return 0
  local out
  out="$(grep -nE -- "$4" "${FILES[@]}" 2>/dev/null)" || return 0
  out="$(printf '%s\n' "$out" | grep -vE ':[0-9]+:[[:space:]]*#')"   # drop comments
  [[ -z "$out" ]] && return 0
  while IFS= read -r m; do finding "$1" "$2" "$3" "$m"; done <<< "$out"
}

echo "=== Buildkite pipeline security scan: ${TARGET} ==="
echo
echo "-- Pipeline configuration checks --"

# Supply chain: plugin pinning
grepf HIGH PIPE001 "unpinned plugin reference (pin to #vX.Y.Z or a commit SHA)" \
  '^[[:space:]]*-[[:space:]]+[A-Za-z0-9._-]+/[A-Za-z0-9._-]+:[[:space:]]*$'
grepf MED  PIPE002 "plugin pinned to a MUTABLE ref (#main/#master/#HEAD) — use a tag/SHA" \
  '#(main|master|HEAD)\b'

# Secrets in config
grepf HIGH PIPE010 "hardcoded AWS access key id" 'AKIA[0-9A-Z]{16}'
grepf HIGH PIPE011 "private key material committed" 'BEGIN[[:space:]]+([A-Z]+[[:space:]]+)?PRIVATE[[:space:]]+KEY'
grepf MED  PIPE012 "possible inline credential literal" \
  '(password|passwd|secret|token|api[_-]?key|access[_-]?key)[\"'\'' ]*[:=][[:space:]]*[\"'\'']?[A-Za-z0-9/+=_-]{8,}'

# Privilege / isolation
grepf HIGH PIPE020 "Docker socket mounted (host daemon = root on agent)" '/var/run/docker\.sock'
grepf HIGH PIPE021 "privileged container" 'privileged[[:space:]]*:[[:space:]]*true|--privileged'
grepf MED  PIPE022 "propagate-environment: true (leaks all job env into the container)" \
  'propagate-environment[[:space:]]*:[[:space:]]*true'

# Injection: untrusted build metadata interpolated into a shell command
grepf MED  PIPE030 "build metadata interpolated into a command (injection risk)" \
  'command[^\n]*\$\{?BUILDKITE_(BRANCH|MESSAGE|TAG|BUILD_AUTHOR|PULL_REQUEST)'
grepf MED  PIPE031 "pipe download into a shell in a step command" \
  '(curl|wget)[^|]*\|[[:space:]]*(bash|sh)\b'
grepf LOW  PIPE032 "TLS verification disabled" '(curl[^\n]*(-k|--insecure)|--no-check-certificate)'

# ---- secret scanner ----------------------------------------------------------
echo
echo "-- Secret scanning --"
if command -v gitleaks >/dev/null 2>&1; then
  echo "gitleaks:"; gitleaks detect --no-banner --redact -s "$ROOT" || finding HIGH PIPE040 "gitleaks found committed secrets"
else
  echo "gitleaks: not installed (recommended for full secret history scanning)"
fi

# ---- advisories the scanner can't verify ------------------------------------
echo
echo "-- Manual-review reminders (not auto-checked) --"
echo "  * Fork/PR builds must not receive secrets or reach privileged queues."
echo "  * Prefer OIDC over long-lived secrets; bind cloud trust to org/pipeline/branch."
echo "  * Gate deploys with concurrency_group + approval; isolate trust via queues/clusters."
echo "  * 'pipeline upload' from untrusted code can inject steps — run it on a restricted queue."

echo
echo "=== Summary: ${HIGH} high, ${MED} medium, ${LOW} low ==="
if (( HIGH > 0 )) && (( NO_FAIL == 0 )); then
  echo "FAIL: high-severity findings present." >&2
  exit 1
fi
exit 0
