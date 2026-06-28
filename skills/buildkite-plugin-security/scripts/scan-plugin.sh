#!/usr/bin/env bash
# Security scanner for a Buildkite plugin repository.
# Static checks for common plugin vulnerabilities + drives external scanners
# (shellcheck, hadolint, gitleaks, gosec, govulncheck, trivy) when installed.
#
# Usage: scan-plugin.sh [plugin-dir] [--no-fail]
#   exits non-zero if any HIGH finding is present (unless --no-fail).
#
# NOTE: intentionally does NOT use `set -e` — we run every check and aggregate.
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
cd "$TARGET" 2>/dev/null || { echo "cannot cd to $TARGET" >&2; exit 2; }

HIGH=0; MED=0; LOW=0
finding() { # <severity> <id> <message> [file:line]
  case "$1" in
    HIGH) HIGH=$((HIGH + 1)) ;;
    MED)  MED=$((MED + 1)) ;;
    LOW)  LOW=$((LOW + 1)) ;;
  esac
  printf '  %-4s [%s] %s%s\n' "$1" "$2" "$3" "${4:+  -> $4}"
}

# ---- collect shell files (known hook dirs + anything with a sh/bash shebang) --
# Scan runtime code (hooks/lib/bin/commands + any sh/bash-shebang file).
# Tests are dev-only and legitimately do destructive things — exclude them.
mapfile -t FILES < <(
  {
    find hooks lib bin commands -type f 2>/dev/null
    grep -rlsE '^#!.*(bash|sh)\b' . 2>/dev/null | sed 's|^\./||'
  } | sort -u | grep -vE '(^|/)tests/|\.bats$|(^|/)\.git/'
)

grepf() { # <severity> <id> <message> <regex>  — scan collected shell files
  ((${#FILES[@]})) || return 0
  local out
  # `--` so patterns beginning with '-' aren't parsed as grep options.
  out="$(grep -nE -- "$4" "${FILES[@]}" 2>/dev/null)" || return 0
  # Drop matches that fall on a full-line comment (file:line:#...).
  out="$(printf '%s\n' "$out" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#')"
  [[ -z "$out" ]] && return 0
  while IFS= read -r m; do finding "$1" "$2" "$3" "$m"; done <<< "$out"
}

echo "=== Buildkite plugin security scan: ${TARGET} ==="
echo
echo "-- Static shell checks --"

# Injection / remote code execution
grepf HIGH PLG001 "eval of (possibly attacker-controlled) input"            '\beval[[:space:]]'
grepf HIGH PLG002 "pipe download straight to a shell (RCE/supply-chain)"     '(curl|wget)[^|]*\|[[:space:]]*(bash|sh)\b'
grepf HIGH PLG003 "secret passed on the command line (use --password-stdin)" 'docker[[:space:]]+login[^\n]*(--password[[:space:]=]|[[:space:]]-p[[:space:]])'
grepf HIGH PLG004 "world-writable permissions"                              'chmod[[:space:]]+(-R[[:space:]]+)?0?777'
grepf HIGH PLG005 "Docker socket exposed into a container"                   '/var/run/docker\.sock'
grepf HIGH PLG006 "privileged container"                                    '--privileged([[:space:]]|$)|privileged[[:space:]]*=[[:space:]]*true'

# Secret hygiene
grepf MED  PLG010 "possible secret written to logs (echo/printf of a secret)" '(echo|printf)[^\n]*(PASSWORD|PASSWD|TOKEN|SECRET|API[_-]?KEY|ACCESS[_-]?KEY)'
grepf MED  PLG011 "tracing enabled (set -x) may leak secrets to logs"         'set[[:space:]]+-[a-z]*x'

# Transport / integrity
grepf HIGH PLG020 "TLS verification disabled"                               '(curl[^\n]*(-k|--insecure)|wget[^\n]*--no-check-certificate)([[:space:]]|$)'
grepf LOW  PLG021 "downloads a file — ensure integrity is verified (checksum/signature)" '(curl|wget)[^\n]*(github|amazonaws|https?://)'

# Filesystem safety
grepf MED  PLG030 "temp file in a predictable path (use mktemp)"             '([>][[:space:]]*|=[[:space:]]*)/tmp/[A-Za-z0-9._-]+'
grepf MED  PLG031 "rm -rf on an unguarded variable"                         'rm[[:space:]]+-rf?[[:space:]]+"?\$\{?[A-Za-z_]'

# ---- per-hook: must fail fast ------------------------------------------------
echo
echo "-- Hook robustness --"
if [[ -d hooks ]]; then
  while IFS= read -r hook; do
    if ! grep -qE 'set[[:space:]]+-[a-z]*e' "$hook"; then
      finding MED PLG040 "hook does not 'set -e' (errors may pass silently)" "$hook"
    fi
    if [[ "$(head -c2 "$hook" 2>/dev/null)" != "#!" ]]; then
      finding MED PLG041 "hook missing a shebang" "$hook"
    fi
  done < <(find hooks -type f 2>/dev/null)
fi

# ---- Dockerfile checks -------------------------------------------------------
echo
echo "-- Container image checks --"
while IFS= read -r df; do
  grep -qE 'RUN[^\n]*(curl|wget)[^\n]*\|[^\n]*(bash|sh)' "$df" && finding HIGH PLG054 "Dockerfile pipes a download into a shell (supply-chain RCE)" "$df"
  grep -qE '^[[:space:]]*FROM[^\n]*:latest' "$df" && finding MED PLG050 "base image pinned to :latest (not reproducible)" "$df"
  grep -qE '^[[:space:]]*FROM[[:space:]]+[^:@[:space:]]+[[:space:]]*$' "$df" && finding MED PLG051 "base image has no tag/digest" "$df"
  grep -nqE '^[[:space:]]*ADD[[:space:]]+https?://' "$df" && finding MED PLG052 "ADD from URL (use COPY + verified download)" "$df"
  grep -qE '^[[:space:]]*USER[[:space:]]' "$df" || finding LOW PLG053 "image never drops root (no USER directive)" "$df"
done < <(find . -name 'Dockerfile*' -type f -not -path '*/.git/*' 2>/dev/null)

# ---- external scanners (best-effort) ----------------------------------------
echo
echo "-- External scanners --"
run_tool() { command -v "$1" >/dev/null 2>&1; }

if run_tool shellcheck && ((${#FILES[@]})); then
  echo "shellcheck:"; shellcheck -s bash -S warning "${FILES[@]}" || finding MED PLG060 "shellcheck reported issues (see above)"
else echo "shellcheck: not installed (recommended)"; fi

if run_tool hadolint; then
  while IFS= read -r df; do echo "hadolint $df:"; hadolint "$df" || finding MED PLG061 "hadolint reported issues" "$df"; done < <(find . -name 'Dockerfile*' -type f -not -path '*/.git/*' 2>/dev/null)
else echo "hadolint: not installed (Dockerfile linter)"; fi

if run_tool gitleaks; then
  echo "gitleaks:"; gitleaks detect --no-banner --redact -s . || finding HIGH PLG062 "gitleaks found committed secrets"
else echo "gitleaks: not installed (secret scanner — recommended)"; fi

if [[ -f go.mod ]]; then
  if run_tool gosec; then echo "gosec:"; gosec ./... || finding MED PLG063 "gosec reported issues"; else echo "gosec: not installed (Go SAST)"; fi
  if run_tool govulncheck; then echo "govulncheck:"; govulncheck ./... || finding HIGH PLG064 "govulncheck found vulnerable dependencies"; else echo "govulncheck: not installed (Go vuln DB)"; fi
fi

if run_tool trivy; then echo "trivy fs:"; trivy fs --quiet --scanners vuln,secret,misconfig . || finding MED PLG065 "trivy reported issues"; else echo "trivy: not installed (deps/secrets/IaC scanner)"; fi

# ---- summary -----------------------------------------------------------------
echo
echo "=== Summary: ${HIGH} high, ${MED} medium, ${LOW} low ==="
if (( HIGH > 0 )) && (( NO_FAIL == 0 )); then
  echo "FAIL: high-severity findings present." >&2
  exit 1
fi
exit 0
