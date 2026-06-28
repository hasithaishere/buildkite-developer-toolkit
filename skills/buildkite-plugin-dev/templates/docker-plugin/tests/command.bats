#!/usr/bin/env bats

# These tests stub `docker` so they run without a real daemon. The stub echoes
# its arguments, which we assert against.

setup() {
  export BUILDKITE_BUILD_CHECKOUT_PATH="/work"
  export BUILDKITE_COMMAND="echo hi"
  STUB_DIR="$(mktemp -d)"
  cat > "${STUB_DIR}/docker" <<'EOF'
#!/bin/bash
echo "docker $*"
EOF
  chmod +x "${STUB_DIR}/docker"
  export PATH="${STUB_DIR}:$PATH"
}

teardown() {
  rm -rf "${STUB_DIR:-}"
}

@test "fails without an image" {
  run "$PWD/hooks/command"
  [ "$status" -eq 1 ]
  [[ "$output" == *"'image' is required"* ]]
}

@test "runs docker with image, workdir volume and command" {
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"docker run --rm"* ]]
  [[ "$output" == *"--volume /work:/workdir"* ]]
  [[ "$output" == *"--workdir /workdir"* ]]
  [[ "$output" == *"alpine:3 /bin/sh -c echo hi"* ]]
}

@test "passes through environment array entries" {
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_ENVIRONMENT_0="FOO=1"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_ENVIRONMENT_1="BAR=2"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"--env FOO=1"* ]]
  [[ "$output" == *"--env BAR=2"* ]]
}

@test "propagate-uid-gid adds --user with numeric ids" {
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_PROPAGATE_UID_GID="true"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"--user $(id -u):$(id -g)"* ]]
}

@test "rejects setting both user and propagate-uid-gid" {
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_USER="1000:1000"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_PROPAGATE_UID_GID="true"

  run "$PWD/hooks/command"

  [ "$status" -eq 1 ]
  [[ "$output" == *"not both"* ]]
}

@test "tty is off by default and opt-in works" {
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"
  run "$PWD/hooks/command"
  [[ "$output" != *"--tty"* ]]

  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_TTY="true"
  run "$PWD/hooks/command"
  [[ "$output" == *"--tty"* ]]
}
