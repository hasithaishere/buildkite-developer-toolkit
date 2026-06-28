# Building external commands safely

When a hook assembles a long command from many optional settings (the
`docker run ...` case), use the incremental **`args+=()` array builder**. This is
the technique behind `docker-buildkite-plugin`. It keeps quoting correct even
when values contain spaces or are empty.

> Reference: https://github.com/buildkite-plugins/docker-buildkite-plugin

## The pattern

```bash
args=( run --rm )                                  # start with the always-on bits

# Conditionally append flags:
is_true "$tty" && args+=( --tty )

# Append list settings, each with its flag:
while IFS= read -r vol; do
  args+=( --volume "$vol" )
done < <(plugin_read_list VOLUMES)

# Finally, exec with the array expanded — quoting preserved:
exec docker "${args[@]}" "$image" /bin/sh -c "$BUILDKITE_COMMAND"
```

Rules:
- **Always quote `"${args[@]}"`** on use. Never build a command as a single
  string and `eval` it.
- Append flag and value as **separate elements**: `args+=( --env "$v" )`, not
  `args+=( "--env $v" )`.
- Keep the "always-on" flags at the top so the shape is obvious.

## Boolean convention: `is_true`

buildkite-plugins treat `true`, `on`, and `1` as truthy. Use a helper rather
than `== "true"` so users can write any of them:

```bash
is_true() { [[ "${1:-}" =~ ^(true|on|1)$ ]]; }

if is_true "${BUILDKITE_PLUGIN_MY_PLUGIN_DEBUG:-false}"; then set -x; fi
```
(`is_true` ships in the toolkit's `templates/bash-plugin/lib/plugin.bash`.)

## Validate mutually-exclusive options early

Fail fast, before doing any work, with an actionable message:

```bash
if [[ -n "$user" ]] && is_true "$propagate_uid_gid"; then
  echo "+++ :boom: my-plugin: set either 'user' or 'propagate-uid-gid', not both" >&2
  exit 1
fi
```

## UID/GID propagation (avoid root-owned files)

Containers run as root by default, so files they create on the mounted checkout
end up root-owned and the agent can't clean them. Offer `propagate-uid-gid`:

```bash
if is_true "$propagate_uid_gid"; then
  args+=( --user "$(id -u):$(id -g)" )
fi
```

## Environment propagation

Forward selected host env into the container. Buildkite writes the job's env to
`$BUILDKITE_ENV_FILE`; pass names through (not values) so secrets aren't echoed:

```bash
if is_true "$propagate_environment" && [[ -f "${BUILDKITE_ENV_FILE:-}" ]]; then
  while IFS= read -r line; do
    args+=( --env "${line%%=*}" )   # name only; docker reads the value from env
  done < "$BUILDKITE_ENV_FILE"
fi
```

## Platform-specific defaults

Set defaults per platform, then let the user override:

```bash
tty_default='on'
is_windows && tty_default=''
is_true "${BUILDKITE_PLUGIN_MY_PLUGIN_TTY:-$tty_default}" && args+=( --tty )
```

## Checklist
- [ ] `args=()` builder, `"${args[@]}"` on use, flag+value as separate elements.
- [ ] `is_true` for all booleans (accept true/on/1).
- [ ] Mutually-exclusive options validated up front.
- [ ] `propagate-uid-gid` offered to avoid root-owned files.
- [ ] Env propagation passes **names**, not secret values.
- [ ] No `eval`; no unquoted expansions.
