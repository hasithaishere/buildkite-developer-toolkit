# Structuring a non-trivial Bash plugin

A one-file hook is fine for a simple plugin. Once it grows (multiple hooks,
sub-commands, shared logic), adopt the structure used by mature plugins like
`buildkite-plugins/docker-compose-buildkite-plugin`.

> Reference: https://github.com/buildkite-plugins/docker-compose-buildkite-plugin

## Layout

```
your-plugin-buildkite-plugin/
├── plugin.yml
├── hooks/
│   ├── command            # thin entrypoint: source libs, dispatch
│   ├── pre-command        # setup (pull/validate)
│   └── post-command       # cleanup
├── lib/
│   ├── plugin.bash        # BUILDKITE_PLUGIN_* readers (see template)
│   └── shared.bash        # domain helpers shared across hooks/commands
├── commands/
│   ├── run.sh             # one file per sub-command
│   ├── build.sh
│   └── push.sh
├── tests/
│   ├── command.bats
│   └── run.bats
├── docs/
└── .buildkite/pipeline.yml
```

## 1. Shared helper library (`lib/`)

Put the `BUILDKITE_PLUGIN_*` readers in `lib/plugin.bash` and source them from
every hook. The toolkit ships a ready-to-use copy in
`templates/bash-plugin/lib/plugin.bash` with:

- `plugin_read_config KEY [default]` — read a scalar.
- `plugin_config_exists KEY` — is it set?
- `plugin_read_list KEY` — read an indexed array (`KEY_0`, `KEY_1`, ...) or a
  scalar fallback, one element per line.
- `plugin_read_list_into_result PREFIX` — read into the global `result` array
  (whitespace-safe).
- `in_array needle "${haystack[@]}"` — membership test.

These rely on Bash **indirect expansion** (`${!var}`) and treat empty/unset as
the list terminator — matching the canonical buildkite-plugins behavior.

## 2. The thin entrypoint hook

`hooks/command` resolves its own directory, sources the libs, sets the prefix,
then dispatches:

```bash
#!/bin/bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$DIR/../lib/plugin.bash"
# shellcheck source=/dev/null
. "$DIR/../lib/shared.bash"

# shellcheck disable=SC2034  # used by the sourced helpers
PLUGIN_PREFIX="BUILDKITE_PLUGIN_MY_PLUGIN"

# Build the list of requested sub-commands.
commands=()
plugin_config_exists BUILD && commands+=("build")
plugin_config_exists RUN   && commands+=("run")
plugin_config_exists PUSH  && commands+=("push")

if [[ ${#commands[@]} -lt 1 ]]; then
  echo "+++ :boom: my-plugin: specify at least one of build/run/push" >&2
  exit 1
fi

# Source only the sub-commands that were requested (shared context).
in_array "build" "${commands[@]}" && . "$DIR/../commands/build.sh"
in_array "run"   "${commands[@]}" && . "$DIR/../commands/run.sh"
in_array "push"  "${commands[@]}" && . "$DIR/../commands/push.sh"
```

Sourcing (not exec-ing) the sub-command files lets them share helper functions
and already-parsed config without re-reading the environment.

## 3. Multiple hooks

Split lifecycle responsibilities:
- `pre-command` — pull images, validate prerequisites, warm caches.
- `command` — do the work / dispatch.
- `post-command` or `pre-exit` — **cleanup that must always run** (remove
  containers/volumes). Guard cleanup so it only removes what you created.

## 4. Robustness patterns worth copying

- **Retry flaky operations.** Expose `*-retries` settings (e.g. `pull-retries`,
  `push-retries`) and loop with backoff around network calls.
- **Environment propagation.** Offer opt-in flags to forward env/credentials
  into the workload (`propagate-environment`, `propagate-aws-auth-tokens`, ...)
  rather than leaking everything by default.
- **Skips/escape hatches.** `skip-checkout`, `skip-pull`-style flags let users
  work around edge cases without forking the plugin.
- **Clear error blocks.** Print a `+++ <plugin> error` header plus an actionable
  message, then `exit 1`.
- **Cross-platform.** On Git Bash/Windows, set `MSYS_NO_PATHCONV=1` around
  commands that pass Unix-style paths so MSYS doesn't rewrite them.
- **Backward compatibility.** Support old + new CLI versions / option names
  (docker-compose supports both CLI v1 and v2).

## When NOT to bother
If your plugin is one hook with a handful of settings, keep it as a single
`hooks/command` (the simple `templates/bash-plugin` form). Reach for `lib/` +
`commands/` only when shared logic or multiple sub-commands justify it.
