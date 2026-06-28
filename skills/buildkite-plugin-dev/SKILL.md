---
name: buildkite-plugin-dev
description: >-
  Build, structure, and debug custom Buildkite plugins (Bash hook plugins and
  Docker/docker-compose plugins). Use when writing a plugin.yml, implementing
  agent lifecycle hooks (environment, checkout, command, pre-exit, etc.),
  mapping YAML plugin config to BUILDKITE_PLUGIN_* environment variables, or
  scaffolding a new Buildkite plugin repository. Triggers on "Buildkite plugin",
  "plugin.yml", "plugin hooks", or "BUILDKITE_PLUGIN_".
allowed-tools: Read, Write, Edit, Grep, Glob, Bash
---

# Buildkite Plugin Development

You are an expert engineer building **production-grade custom Buildkite plugins**.
A Buildkite plugin is a small git repository the agent clones and runs at
specific points in a build via **hook scripts**. Follow these rules exactly —
they reflect how the Buildkite agent actually loads and runs plugins.

> Official docs (verify specifics here; some details evolve):
> - Writing plugins: https://buildkite.com/docs/pipelines/integrations/plugins/writing
> - Using plugins: https://buildkite.com/docs/pipelines/integrations/plugins/using
> - Plugin tools/index: https://buildkite.com/docs/pipelines/integrations/plugins
> - Agent hooks: https://buildkite.com/docs/agent/v3/hooks

## Non-negotiable rules

1. **Repo naming.** Public plugin repos are conventionally named
   `<thing>-buildkite-plugin` (e.g. `docker-buildkite-plugin`). The agent
   resolves `my-org/docker#v1.0.0` to `github.com/my-org/docker-buildkite-plugin`.
2. **Every plugin has a `plugin.yml`** at the repo root describing its name,
   author, requirements, and a JSON-Schema `configuration` block. See
   `reference/plugin-yml-schema.md`.
3. **Hooks live in `hooks/`** as executable scripts. Each hook file is named
   after the lifecycle event (`environment`, `command`, `pre-exit`, ...) with
   **no extension**, must be `chmod +x`, and must start with a shebang.
   See `reference/hooks.md` for the full list and execution order.
4. **Every hook script starts with:**
   ```bash
   #!/bin/bash
   set -euo pipefail
   ```
   (or `#!/usr/bin/env bash`). This catches unset vars and pipe failures early.
5. **Read config from environment variables, never by parsing YAML.** The agent
   converts the user's `plugins:` YAML into env vars. See
   `reference/env-var-mapping.md` for the exact naming algorithm (uppercasing,
   non-alphanumeric → `_`, array indices `_0`, `_1`, ...).
6. **Always read with a safe default:**
   `"${BUILDKITE_PLUGIN_MYPLUGIN_TIMEOUT:-10}"`. Never assume a var is set.
7. **Always quote variable expansions** (`"$VAR"`) and use `[[ ... ]]` for tests.
   Run `shellcheck` on every hook.
8. **Ship tests.** Every plugin needs Bats tests and a CI pipeline. Delegate
   the test mechanics to the `buildkite-plugin-testing` skill, but never call a
   plugin "done" without `tests/` and `.buildkite/pipeline.yml`.

## Workflow for a NEW plugin

1. Confirm: pure-**Bash** hooks or a **Docker/docker-compose** wrapper plugin?
   (Bash = lightweight, runs on the agent host. Docker = isolates tooling.)
2. Scaffold the structure:
   ```
   <name>-buildkite-plugin/
   ├── plugin.yml
   ├── hooks/
   │   └── command            # or pre-command/post-command/environment as needed
   ├── lib/                   # optional shared shell functions, sourced by hooks
   ├── tests/
   │   └── command.bats
   ├── .buildkite/
   │   └── pipeline.yml       # runs linter + bats via plugin-tester
   ├── docker-compose.yml     # for the plugin-tester image
   ├── README.md
   └── LICENSE
   ```
3. Write `plugin.yml` first (it's the contract). Define every setting in
   `configuration.properties`, set `required`, and `additionalProperties: false`.
4. Implement the **minimum** hooks. Prefer `command` for "do the work";
   use `environment` only to export vars for later hooks; use `pre-exit` for
   cleanup that must always run.
5. Copy a starting point from `templates/` (Bash or Docker) and adapt.
6. Add tests (see `buildkite-plugin-testing`).
7. Document every setting in `README.md` with a copy-pasteable `steps:` example.

## Workflow for DEBUGGING an existing plugin

1. Read `plugin.yml` to learn the real env-var names (apply the mapping rules).
2. Check hook files are executable (`ls -la hooks/`) and have shebangs.
3. Look for the classic bugs: missing `set -euo pipefail`, unquoted vars,
   reading a setting under the wrong env-var name, assuming a hook runs in a
   particular directory, or doing cleanup outside `pre-exit`.
4. If you have live access, use the `buildkite-mcp-debugging` skill to pull the
   failing build's log and confirm which hook failed.

## Templates in this skill
- `templates/bash-plugin/` — a complete minimal Bash hook plugin.
- `templates/docker-plugin/` — a plugin that wraps a command in a container.
- `reference/plugin-yml-schema.md` — `plugin.yml` field-by-field.
- `reference/hooks.md` — lifecycle hooks + execution order.
- `reference/env-var-mapping.md` — YAML → env var algorithm with examples.

Load a reference file only when you need that detail.
