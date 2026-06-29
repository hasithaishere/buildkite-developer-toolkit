#!/usr/bin/env bats

# Run with the official tester image:
#   docker run --rm -v "$PWD:/plugin:ro" buildkite/plugin-tester:latest
# or via docker-compose (see docker-compose.yml): docker-compose run --rm tests

setup() {
  # Point hooks at the command hook under test.
  export BATS_TEST_DIRNAME
}

@test "prints message with default prefix" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_MESSAGE="hello"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [ "$output" = "[example] hello" ]
}

@test "applies a custom prefix" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_MESSAGE="hello"
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_PREFIX="[ci]"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [ "$output" = "[ci] hello" ]
}

@test "uppercases when requested" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_MESSAGE="hello"
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_UPPERCASE="true"

  run "$PWD/hooks/command"

  [ "$status" -eq 0 ]
  [ "$output" = "[EXAMPLE] HELLO" ]
}

@test "fails when message is missing" {
  run "$PWD/hooks/command"

  [ "$status" -eq 1 ]
  [[ "$output" == *"'message' is required"* ]]
}
