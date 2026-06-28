# Agent lifecycle hooks & plugin hooks

A Buildkite build runs through a fixed sequence of lifecycle phases. At each
phase the agent runs hooks from three places, in this order:

1. **Agent hooks** — global, on the agent host (`$BUILDKITE_HOOKS_PATH`).
2. **Plugin hooks** — `hooks/<name>` in each plugin, in the order plugins are
   listed on the step.
3. **Repository hooks** — `.buildkite/hooks/<name>` in the checked-out repo.

As a plugin author you implement **plugin hooks** (item 2).

## Execution order (per step)

```
environment        ← export vars for the rest of the build (no repo yet)
pre-checkout
checkout           ← overriding this REPLACES the default git checkout
post-checkout
pre-command
command            ← overriding this REPLACES the step's own command
post-command
pre-artifact       ← before automatic artifact upload
post-artifact      ← after automatic artifact upload
pre-exit           ← ALWAYS runs, even on failure — use for cleanup
```

Notes:
- `pre-bootstrap` is an **agent-level** hook only (it can reject a job before
  anything runs); plugins cannot provide it.
- **Agent ≥ 3.15.0:** if multiple `checkout` or `command` hooks are found
  across plugins, **only the first of each type runs**. Other hook types
  (`environment`, `pre-command`, `post-command`, `pre-exit`, ...) all run, in
  plugin order. So prefer `pre-command`/`post-command` when you want to
  *augment* rather than *replace* the user's command.
- **Exit-code replacement:** if a `post-command`, `pre-artifact`,
  `post-artifact`, or `pre-exit` hook fails, its non-zero exit code can replace
  the command's exit code as the job's final result. Keep these hooks robust.
- The `environment` hook runs **once per container context** (once in the
  checkout container, once in each command container), so don't assume it runs
  exactly once.

## Which hook should I use?

| Goal | Hook |
|------|------|
| Export env vars / secrets for later hooks | `environment` |
| Validate config, fail fast | `environment` or `pre-command` |
| Do work *around* the user's command | `pre-command` / `post-command` |
| Fully replace what the step runs | `command` |
| Custom clone logic (sparse, mirrors) | `checkout` |
| Upload extra artifacts / reports | `pre-artifact` / `post-artifact` |
| Cleanup that must run on success AND failure | `pre-exit` |

## Important runtime facts

- **`environment` runs before checkout**, so the repo is NOT on disk yet. Don't
  read files from the repo here.
- **Exported vars persist** to later hooks of the same job. `export FOO=bar` in
  `environment` is visible in `command`.
- **`pre-exit` always runs.** Make cleanup idempotent and guard it: only tear
  down what you actually created (check a marker var you set earlier).
- **Don't assume the working directory.** Use `$BUILDKITE_BUILD_CHECKOUT_PATH`
  for the repo and `$BUILDKITE_PLUGIN_…` for config. The plugin's own files are
  reachable via the directory the hook script lives in:
  ```bash
  DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  source "${DIR}/../lib/shared.bash"
  ```

## Useful agent-provided env vars
`BUILDKITE_COMMAND`, `BUILDKITE_BUILD_CHECKOUT_PATH`, `BUILDKITE_BRANCH`,
`BUILDKITE_COMMIT`, `BUILDKITE_PIPELINE_SLUG`, `BUILDKITE_BUILD_NUMBER`,
`BUILDKITE_LABEL`, `BUILDKITE_REPO`, `BUILDKITE_AGENT_META_DATA_*`.

See https://buildkite.com/docs/pipelines/configure/environment-variables for the
full list (it changes over time — verify rather than memorize).
