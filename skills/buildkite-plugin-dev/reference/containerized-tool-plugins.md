# Packaging a plugin as its own Docker image

There are **three distinct relationships** a plugin can have with Docker — don't
confuse them:

1. **Wrap the user's command in a container** — the plugin runs *your build
   step* inside an image (`templates/docker-plugin`). The image is the user's
   choice.
2. **Ship the plugin's own tool as an image** — the plugin *is* a program
   (often Ruby/Python/Node) baked into a published image; the hook just
   `docker run`s it. This is the `test-summary` model, covered here.
3. **Compiled binary** — the plugin is a Go binary downloaded by a shim
   (`reference/compiled-binary-plugins.md`).

Use model 2 when your plugin's logic needs a runtime/libraries you don't want to
require on every agent (e.g. a Ruby parser with gems).

> Reference: https://github.com/bugcrowd/test-summary-buildkite-plugin
> Runnable template: `templates/containerized-tool-plugin/` (Dockerfile +
> `bin/run` + credential-passing wrapper hook; verified with bats + shellcheck).
> Scaffold one with: `scaffold.sh <name> container`.

## The hook wrapper

```bash
#!/bin/bash
set -euo pipefail

# Pin the image to the plugin's released version (not :latest) for reproducibility.
image="bugcrowd/test-summary-buildkite-plugin:${PLUGIN_VERSION:-v1.11.0}"

is_true() { [[ "${1:-}" =~ ^(true|on|1)$ ]]; }

# Escape hatch: run the tool directly if it's installed (no Docker on agent).
if is_true "${BUILDKITE_PLUGIN_TEST_SUMMARY_RUN_WITHOUT_DOCKER:-false}"; then
  exec "$DIR/../bin/run"
fi

docker run --rm \
  -e BUILDKITE_BUILD_ID -e BUILDKITE_JOB_ID -e BUILDKITE_PLUGINS \
  -e BUILDKITE_AGENT_ID -e BUILDKITE_AGENT_ACCESS_TOKEN -e BUILDKITE_AGENT_ENDPOINT \
  -e HTTP_PROXY -e HTTPS_PROXY \
  "$image"
```

## The key technique: let the container call `buildkite-agent`

For the containerized tool to download artifacts and post annotations, it must
reach the Buildkite Agent API. Pass these env vars into the container:

- `BUILDKITE_AGENT_ACCESS_TOKEN` — authenticates to the agent API. **This is a
  credential** — pass it via `-e` (inherits from the agent), never log it.
- `BUILDKITE_AGENT_ENDPOINT` — the API endpoint.
- `BUILDKITE_JOB_ID`, `BUILDKITE_BUILD_ID`, `BUILDKITE_AGENT_ID` — identify the job.
- `HTTP_PROXY`/`HTTPS_PROXY` — so the container honors the agent's proxy.

With those, code inside the image can run `buildkite-agent artifact download` and
`buildkite-agent annotate` exactly as a hook would (see
`reference/buildkite-agent-cli.md`).

## Practices to copy
- **Pin the image to the plugin version** (derive from the plugin ref or a
  `PLUGIN_VERSION`); avoid `:latest` in CI.
- **Offer `run-without-docker`** so agents that already have the runtime (or
  can't run Docker-in-Docker) can skip the container.
- **Be non-fatal by default**; gate failure behind `fail-on-error`.
- **Mount what the tool needs** (e.g. the checkout) read-only when possible.
- Keep the hook tiny — all logic lives in the image, tested in its own language
  (the real plugin uses RSpec + docker-compose).

## Trade-offs vs. compiled binary
| | Container image | Compiled binary (Go) |
|---|---|---|
| Agent prereq | Docker | none (shim downloads) |
| Cold start | image pull | binary download (smaller) |
| Best when | rich runtime/libs needed | speed + zero deps |
