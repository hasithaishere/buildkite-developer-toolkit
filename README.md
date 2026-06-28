# Buildkite Developer Toolkit

A Claude Code **plugin** that bundles a focused set of **skills** for working
with Buildkite — for both **plugin developers** (writing custom Buildkite
plugins) and **DevOps/platform engineers** (designing, setting up, validating,
and debugging pipelines).

The skills are grounded in the official Buildkite documentation and are built to
**stay accurate**: version-sensitive details are verified at runtime via
documentation search and (optionally) the live Buildkite MCP server.

## What's inside

| Skill | For | What it does |
|-------|-----|--------------|
| `buildkite-plugin-bootstrap` | Plugin devs | Scaffolds a complete new plugin repo (plugin.yml, hooks, tests, CI) via an executable generator — **Bash, Docker, Go, or container** style. |
| `buildkite-plugin-dev` | Plugin devs | Env-var mapping, hook architecture/order, `plugin.yml` schema; Bash (with reusable `lib/plugin.bash` helpers + `commands/` structure), Docker, **and** compiled-Go (downloader-shim + GoReleaser) plugin templates; advanced plugin.yml patterns; command-builder, stateful restore/save + pluggable-backend patterns, `buildkite-agent` CLI (annotations/artifacts/meta-data), containerized-tool packaging, and registry-auth/credential plugins (`--password-stdin`, OIDC→ECR). |
| `buildkite-plugin-testing` | Plugin devs | Bats tests, `plugin-tester`/`plugin-linter`, shellcheck, command stubbing, plugin CI. |
| `buildkite-plugin-security` | Plugin devs | **Security audit + scanner** for plugin code: injection, secret leakage, supply chain, privilege, TLS — runs `scan-plugin.sh` + shellcheck/hadolint/gitleaks/gosec/govulncheck/trivy. |
| `pipeline-architecture` | DevOps | Dynamic pipelines, DAGs (`depends_on`/`key`), matrix, groups, retries, concurrency, queues; **validation with `--dry-run`**; a secure-by-default **setup guide** + starter. |
| `pipeline-security` | DevOps | **Security audit + scanner** for pipelines/agents: secrets, OIDC, plugin pinning, agent-hook controls (`pre-bootstrap`/allowed-plugins/signed pipelines), untrusted-PR safety — runs `scan-pipeline.sh` + gitleaks. |
| `buildkite-mcp-debugging` | Both | Inspect live builds/logs via the Buildkite MCP server; real-time docs verification. |

Each skill bundles `reference/` deep-dives and `templates/` you can copy.

## Install

This repo is a Claude Code plugin distributed via its own marketplace.

```text
# In Claude Code:
/plugin marketplace add hasithaishere/buildkite-developer-toolkit
/plugin install buildkite-developer-toolkit@buildkite-developer-toolkit
```

Or test it locally without installing:

```bash
claude --plugin-dir /path/to/buildkite-developer-toolkit
```

Once enabled, the skills activate automatically when your prompt matches their
descriptions (e.g. "write a Buildkite plugin", "design a pipeline", "why did my
build fail"). You can also invoke the bootstrap skill directly:

```text
/buildkite-developer-toolkit:buildkite-plugin-bootstrap my-plugin bash
```

## Quick starts

**Bootstrap a new plugin** (Bash, Docker, Go, or container)
```text
Ask Claude: "Bootstrap a new Buildkite plugin called slack-notify in bash."
```
…or run the generator directly:
```bash
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh slack-notify   bash
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh run-in-docker  docker
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh metrics-report go    # compiled binary + GoReleaser
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh test-report   container  # plugin packaged as a Docker image
```

The **Go** style mirrors how the most-skilled production plugins (e.g.
[`monorepo-diff`](https://github.com/buildkite-plugins/monorepo-diff-buildkite-plugin))
are built: a thin downloader-shim hook that fetches a checksum-verified,
cross-compiled binary from GitHub releases, with real `go test` coverage.

**Security review** (scanners exit non-zero on HIGH findings — wire into CI)
```bash
# audit a plugin's code
bash skills/buildkite-plugin-security/scripts/scan-plugin.sh   ./my-plugin-buildkite-plugin
# audit a pipeline / agent repo
bash skills/pipeline-security/scripts/scan-pipeline.sh         .
```
```text
Ask Claude: "Do a full security review of this Buildkite plugin / pipeline."
```

**Design + validate a pipeline**
```text
Ask Claude: "Design a Buildkite pipeline that builds, tests in a matrix, scans
for security, then deploys to prod behind an approval — and validate it."
```
Validation uses:
```bash
buildkite-agent pipeline upload .buildkite/pipeline.yml --dry-run
```

## Connecting the Buildkite MCP server (optional)

The plugin is **skills-only by default and ships no credentials.** To let Claude
read your real builds and logs, add the remote Buildkite MCP server once:

```bash
# Read-only is recommended for debugging:
claude mcp add --transport http buildkite-ro https://mcp.buildkite.com/mcp/readonly \
  --header "X-Buildkite-Toolsets: user,pipelines,builds,agents"

# Full access (create/update pipelines, trigger builds):
claude mcp add --transport http buildkite https://mcp.buildkite.com/mcp
```

The remote server authenticates via Buildkite's OAuth flow on first use. A
ready-to-copy `.mcp.json.example` is included if you prefer project-level config.

## Plugin patterns captured

The `buildkite-plugin-dev` skill's references are distilled from the best
real-world plugins in the ecosystem — each contributing a distinct archetype:

| Source plugin | Pattern captured | Reference |
|---------------|------------------|-----------|
| (Buildkite docs) | env-var mapping, hooks & order, `plugin.yml` schema | `env-var-mapping`, `hooks`, `plugin-yml-schema` |
| docker-compose | `lib/` helpers, `commands/` dispatch, stub testing | `bash-plugin-structure` |
| docker | `args+=()` command builder, `is_true`, UID/GID + env propagation | `building-commands` |
| monorepo-diff | compiled-Go downloader-shim + GoReleaser | `compiled-binary-plugins` |
| cache | stateful restore/save, pluggable backends, key templating | `stateful-and-backend-plugins` |
| test-summary | `buildkite-agent` CLI (annotate/artifact/meta-data), image packaging | `buildkite-agent-cli`, `containerized-tool-plugins` |
| docker-login + ecr | registry auth: env-hook login, `--password-stdin`, OIDC→ECR | `auth-and-registry-plugins` |

Four runnable, tested templates cover the styles: `bash-plugin`,
`docker-plugin`, `go-plugin`, `containerized-tool-plugin`.

## Accuracy & verification

These skills were written against the official Buildkite docs and validated
(YAML parses, shell passes syntax checks, the scaffolder runs end-to-end). Because
Buildkite evolves, the skills instruct Claude to **verify version-sensitive
details at runtime** against `buildkite.com/docs`. Treat example plugin version
tags (e.g. `docker#v5.11.0`) as placeholders — pin to current stable tags.

## Repository layout

```
buildkite-developer-toolkit/
├── .claude-plugin/
│   ├── plugin.json          # plugin manifest
│   └── marketplace.json     # makes it installable
├── skills/
│   ├── buildkite-plugin-bootstrap/   (SKILL.md + scripts/scaffold.sh)
│   ├── buildkite-plugin-dev/         (SKILL.md + reference/ + templates/)
│   ├── buildkite-plugin-testing/     (SKILL.md)
│   ├── buildkite-plugin-security/    (SKILL.md + reference/ + scripts/scan-plugin.sh)
│   ├── pipeline-architecture/        (SKILL.md + reference/ + templates/)
│   ├── pipeline-security/            (SKILL.md + reference/ + scripts/scan-pipeline.sh)
│   └── buildkite-mcp-debugging/      (SKILL.md)
├── .mcp.json.example        # optional MCP wiring (no secrets bundled)
├── README.md
└── LICENSE
```

## License

MIT — see [LICENSE](LICENSE).
