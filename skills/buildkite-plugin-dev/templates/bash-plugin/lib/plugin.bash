#!/bin/bash
# Reusable helpers for reading BUILDKITE_PLUGIN_* configuration.
# Distilled from buildkite-plugins/docker-compose-buildkite-plugin's lib/shared.bash.
#
# Set PLUGIN_PREFIX before using, e.g.:
#   PLUGIN_PREFIX="BUILDKITE_PLUGIN_EXAMPLE_BASH"
# Then:
#   msg="$(plugin_read_config MESSAGE "default")"
#   while read -r v; do echo "$v"; done < <(plugin_read_list VOLUMES)

# Read a scalar setting with an optional default.
# usage: plugin_read_config KEY [default]
plugin_read_config() {
  local var="${PLUGIN_PREFIX}_${1}"
  local default="${2:-}"
  echo "${!var:-$default}"
}

# True if a setting is set (even if empty).
# usage: plugin_config_exists KEY
plugin_config_exists() {
  local var="${PLUGIN_PREFIX}_${1}"
  [[ -n "${!var+x}" ]]
}

# Read an indexed list (PREFIX_0, PREFIX_1, ...) OR a single scalar at PREFIX,
# emitting one element per line. Stops at the first empty/unset index.
# usage: prefix_read_list BUILDKITE_PLUGIN_EXAMPLE_BASH_VOLUMES
prefix_read_list() {
  local prefix="$1"
  local parameter="${prefix}_0"

  if [[ -n "${!parameter:-}" ]]; then
    local i=0
    parameter="${prefix}_${i}"
    while [[ -n "${!parameter:-}" ]]; do
      echo "${!parameter}"
      i=$((i + 1))
      parameter="${prefix}_${i}"
    done
  elif [[ -n "${!prefix:-}" ]]; then
    echo "${!prefix}"
  fi
}

# Read a plugin list setting by KEY (prefixed automatically).
# usage: plugin_read_list VOLUMES
plugin_read_list() {
  prefix_read_list "${PLUGIN_PREFIX}_$1"
}

# Read an indexed list into the global `result` array (preserves whitespace
# better than a subshell). Returns non-zero if the list is empty.
# usage: plugin_read_list_into_result BUILDKITE_PLUGIN_EXAMPLE_BASH_VOLUMES
#        printf '%s\n' "${result[@]}"
plugin_read_list_into_result() {
  local prefix="$1"
  local parameter="${prefix}_0"
  result=()

  if [[ -n "${!parameter:-}" ]]; then
    local i=0
    parameter="${prefix}_${i}"
    while [[ -n "${!parameter:-}" ]]; do
      result+=("${!parameter}")
      i=$((i + 1))
      parameter="${prefix}_${i}"
    done
  elif [[ -n "${!prefix:-}" ]]; then
    result+=("${!prefix}")
  fi

  [[ ${#result[@]} -gt 0 ]] || return 1
}

# Membership test. usage: in_array "needle" "${haystack[@]}"
in_array() {
  local e
  for e in "${@:2}"; do [[ "$e" == "$1" ]] && return 0; done
  return 1
}

# Truthiness test using the buildkite-plugins convention (true/on/1).
# usage: is_true "$(plugin_read_config DEBUG false)" && set -x
is_true() {
  [[ "${1:-}" =~ ^(true|on|1)$ ]]
}
