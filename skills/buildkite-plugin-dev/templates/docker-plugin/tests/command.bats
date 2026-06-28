#!/usr/bin/env bats

# These tests stub `docker` so they run without a real daemon.
# The plugin-tester image puts test stubs ahead of real binaries on PATH.

setup() {
  export BUILDKITE_BUILD_CHECKOUT_PATH="/work"
  export BUILDKITE_COMMAND="echo hi"
}

stub_docker() {
  # Create a fake docker on PATH that echoes its args.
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

@test "invokes docker run with the image and command" {
  stub_docker
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"docker run"* ]]
  [[ "$output" == *"alpine:3"* ]]
  [[ "$output" == *"echo hi"* ]]
}

@test "passes through environment array entries" {
  stub_docker
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_IMAGE="alpine:3"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_ENVIRONMENT_0="FOO=1"
  export BUILDKITE_PLUGIN_EXAMPLE_DOCKER_ENVIRONMENT_1="BAR=2"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"--env FOO=1"* ]]
  [[ "$output" == *"--env BAR=2"* ]]
}
