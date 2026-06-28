#!/usr/bin/env bats

# Verifies the pre-bootstrap and environment allow-list gates accept compliant
# jobs and reject non-compliant ones. No real agent needed.

HOOKS="$BATS_TEST_DIRNAME/.."

setup() {
  ENVFILE="$(mktemp)"
  export BUILDKITE_ENV_FILE="$ENVFILE"
}
teardown() { rm -f "${ENVFILE:-}"; }

write_env() { printf '%s\n' "$@" > "$ENVFILE"; }

@test "pre-bootstrap: accepts allow-listed repo + plugin" {
  write_env \
    "BUILDKITE_REPO=git@github.com:my-org/app.git" \
    "BUILDKITE_PLUGINS=[{\"my-org/docker#v1.0.0\":{}}]" \
    "BUILDKITE_COMMAND=make test"
  run "$HOOKS/pre-bootstrap"
  [ "$status" -eq 0 ]
  [[ "$output" == *"passed policy checks"* ]]
}

@test "pre-bootstrap: rejects a non-allow-listed repo" {
  write_env "BUILDKITE_REPO=https://github.com/evil/app.git"
  run "$HOOKS/pre-bootstrap"
  [ "$status" -eq 1 ]
  [[ "$output" == *"repository not allow-listed"* ]]
}

@test "pre-bootstrap: rejects a non-allow-listed plugin" {
  write_env \
    "BUILDKITE_REPO=git@github.com:my-org/app.git" \
    "BUILDKITE_PLUGINS=[{\"sketchy-org/evil#v1\":{}}]"
  run "$HOOKS/pre-bootstrap"
  [ "$status" -eq 1 ]
  [[ "$output" == *"plugin not allow-listed"* ]]
}

@test "pre-bootstrap: blocks an obviously dangerous command" {
  write_env \
    "BUILDKITE_REPO=git@github.com:my-org/app.git" \
    "BUILDKITE_COMMAND=sudo rm -rf /"
  run "$HOOKS/pre-bootstrap"
  [ "$status" -eq 1 ]
  [[ "$output" == *"dangerous command"* ]]
}

@test "environment: rejects a disallowed plugin" {
  export BUILDKITE_PLUGINS='[{"sketchy-org/evil#v1":{}}]'
  run "$HOOKS/environment"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not allow-listed"* ]]
}

@test "environment: passes an allow-listed plugin" {
  export BUILDKITE_PLUGINS='[{"buildkite-plugins/docker#v5.11.0":{}}]'
  run "$HOOKS/environment"
  [ "$status" -eq 0 ]
}
