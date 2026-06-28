#!/usr/bin/env bats

# Stubs `docker` and `buildkite-agent` so the wrapper hook is testable without a
# real daemon or agent. The default stubs echo their args; individual tests
# override the docker stub to simulate failures.

setup() {
  STUB_DIR="$(mktemp -d)"
  printf '#!/bin/bash\necho "docker $*"\n' > "${STUB_DIR}/docker"
  printf '#!/bin/bash\necho "buildkite-agent $*"\n' > "${STUB_DIR}/buildkite-agent"
  chmod +x "${STUB_DIR}/docker" "${STUB_DIR}/buildkite-agent"
  export PATH="${STUB_DIR}:$PATH"
}

teardown() { rm -rf "${STUB_DIR:-}"; }

@test "default path runs the pinned image and passes the agent token" {
  run "$PWD/hooks/command"
  [ "$status" -eq 0 ]
  [[ "$output" == *"docker run --rm"* ]]
  [[ "$output" == *"-e BUILDKITE_AGENT_ACCESS_TOKEN"* ]]
  [[ "$output" == *"example-report-buildkite-plugin:v0.1.0"* ]]
}

@test "run-without-docker executes the tool which annotates" {
  export BUILDKITE_PLUGIN_EXAMPLE_REPORT_RUN_WITHOUT_DOCKER="true"
  export BUILDKITE_PLUGIN_EXAMPLE_REPORT_MESSAGE="hello"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"buildkite-agent annotate"* ]]
  [[ "$output" == *"--context example-report"* ]]
}

@test "non-fatal by default: a tool failure does not fail the hook" {
  printf '#!/bin/bash\nexit 1\n' > "${STUB_DIR}/docker"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [[ "$output" == *"continuing"* ]]
}

@test "fail-on-error propagates the tool's exit code" {
  printf '#!/bin/bash\nexit 7\n' > "${STUB_DIR}/docker"
  export BUILDKITE_PLUGIN_EXAMPLE_REPORT_FAIL_ON_ERROR="true"

  run "$PWD/hooks/command"

  [ "$status" -eq 7 ]
}
