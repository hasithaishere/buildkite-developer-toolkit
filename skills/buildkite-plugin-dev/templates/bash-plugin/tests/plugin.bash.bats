#!/usr/bin/env bats

# Unit tests for the reusable lib/plugin.bash helpers. These need no stubs, so
# they run under plain bats as well as the buildkite/plugin-tester image.

setup() {
  # shellcheck source=/dev/null
  . "$PWD/lib/plugin.bash"
  export PLUGIN_PREFIX="BUILDKITE_PLUGIN_EXAMPLE_BASH"
}

@test "plugin_read_config returns the value" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_MESSAGE="hello"
  run plugin_read_config MESSAGE "fallback"
  [ "$output" = "hello" ]
}

@test "plugin_read_config returns the default when unset" {
  run plugin_read_config MESSAGE "fallback"
  [ "$output" = "fallback" ]
}

@test "plugin_config_exists detects set vs unset" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_FLAG=""
  run plugin_config_exists FLAG
  [ "$status" -eq 0 ]
  run plugin_config_exists MISSING
  [ "$status" -ne 0 ]
}

@test "plugin_read_list reads an indexed array" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_VOLUMES_0="/a:/a"
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_VOLUMES_1="/b:/b"
  run plugin_read_list VOLUMES
  [ "${lines[0]}" = "/a:/a" ]
  [ "${lines[1]}" = "/b:/b" ]
}

@test "plugin_read_list falls back to a scalar" {
  export BUILDKITE_PLUGIN_EXAMPLE_BASH_VOLUMES="/only:/only"
  run plugin_read_list VOLUMES
  [ "${lines[0]}" = "/only:/only" ]
}

@test "in_array finds and rejects" {
  run in_array "b" "a" "b" "c"
  [ "$status" -eq 0 ]
  run in_array "z" "a" "b" "c"
  [ "$status" -ne 0 ]
}

@test "is_true accepts true/on/1 and rejects others" {
  for v in true on 1; do run is_true "$v"; [ "$status" -eq 0 ]; done
  for v in false off 0 "" yes maybe; do run is_true "$v"; [ "$status" -ne 0 ]; done
}
