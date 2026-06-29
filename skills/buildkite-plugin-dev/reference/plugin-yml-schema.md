# `plugin.yml` reference

`plugin.yml` lives at the plugin repo root. It documents the plugin and, via a
JSON-Schema `configuration` block, lets the agent (and `plugin-linter`)
validate how users configure it.

## Fields

| Field | Required | Purpose |
|-------|----------|---------|
| `name` | yes | Human-readable plugin name. |
| `description` | yes | One-line summary. |
| `author` | recommended | URL or name of the maintainer. |
| `requirements` | recommended | List of executables that must exist on the agent (e.g. `docker`, `jq`). |
| `configuration` | recommended | JSON Schema describing accepted settings. |

## Example

```yaml
name: My Plugin
description: Runs a command with retries and a configurable timeout.
author: https://github.com/my-org
requirements:
  - bash
  - jq
configuration:
  properties:
    command:
      type: string
      description: The command to run.
    timeout:
      type: integer
      description: Seconds before the command is killed.
      default: 60
    retries:
      type: integer
      minimum: 0
      default: 0
    environment:
      type: array
      items:
        type: string
  required:
    - command
  additionalProperties: false
```

## Rules

1. **Always set `additionalProperties: false`.** This makes the linter reject
   typo'd or unknown settings instead of silently ignoring them — a huge
   usability win.
2. **List every setting** under `properties`, with a `type` and `description`.
   Descriptions become your README and error messages.
3. **Mark genuinely-required settings** in `required`. Everything else should
   have a sensible default your hooks apply with `:-`.
4. Use schema constraints (`enum`, `minimum`, `pattern`) where they prevent
   misuse.
5. Keep `requirements` honest — if your hook calls `jq`, list `jq`. The
   `plugin-linter` and users rely on it.

## Validating it

The `buildkite/plugin-linter` Docker image checks `plugin.yml` and README:

```bash
docker run --rm -v "$PWD:/plugin:ro" buildkite/plugin-linter --id my-org/my-plugin
```

Wire this into CI — see the `buildkite-plugin-testing` skill.
