# 🛠️ Buildkite Developer Toolkit

[![CI](https://github.com/hasithaishere/buildkite-developer-toolkit/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hasithaishere/buildkite-developer-toolkit/actions/workflows/ci.yml)
[![Security](https://github.com/hasithaishere/buildkite-developer-toolkit/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/hasithaishere/buildkite-developer-toolkit/actions/workflows/security.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

> A production-grade **Claude Code plugin** that turns Claude into an expert
> Buildkite engineer — for building **custom plugins** and for designing,
> securing, and debugging **CI/CD pipelines**.

It bundles seven focused **skills**, four runnable **plugin templates**, eleven
**reference guides**, two executable **security scanners**, and tested
**agent-hook security gates** — all grounded in the official Buildkite docs and
distilled from the best plugins in the ecosystem. Everything is verified:
`shellcheck`-clean, `bats`/`go test`-green, and it passes its **own** security
scanners.

---

## Table of contents
- [Who it's for](#who-its-for)
- [Architecture](#architecture)
- [What's inside](#whats-inside)
- [Which skill do I need?](#which-skill-do-i-need)
- [Install](#install)
- [Quick starts](#quick-starts)
- [Plugin development](#plugin-development)
- [Pipeline setup (secure by default)](#pipeline-setup-secure-by-default)
- [Security](#security)
- [Live debugging with MCP](#live-debugging-with-mcp)
- [Patterns captured](#patterns-captured)
- [CI & security automation](#ci--security-automation)
- [Accuracy & verification](#accuracy--verification)
- [Repository layout](#repository-layout)
- [License](#license)

---

## Who it's for

| Audience | What they get |
|----------|---------------|
| **Plugin developers** | Scaffold, write, test, and security-audit custom Buildkite plugins (Bash, Docker, compiled-Go, or containerized-tool). |
| **DevOps / platform engineers** | Design, validate, secure, and debug dynamic pipelines; harden self-hosted agents. |

---

## Architecture

```mermaid
flowchart TD
  U["You + Claude Code"] --> P["Buildkite Developer Toolkit<br/>Claude plugin"]

  P --> DEV["🧩 Plugin development"]
  P --> OPS["🏗️ Pipeline / CI-CD"]
  P --> SEC["🔒 Security"]
  P -.->|optional| MCP["📡 Buildkite MCP server<br/>live builds and logs"]

  DEV --> S1["buildkite-plugin-bootstrap"]
  DEV --> S2["buildkite-plugin-dev"]
  DEV --> S3["buildkite-plugin-testing"]
  OPS --> S4["pipeline-architecture"]
  SEC --> S5["buildkite-plugin-security"]
  SEC --> S6["pipeline-security"]
  P  --> S7["buildkite-mcp-debugging"]

  S2 --> R["11 reference guides"]
  S2 --> T["4 tested templates"]
  S5 --> SC1["scan-plugin.sh"]
  S6 --> SC2["scan-pipeline.sh"]
  S6 --> AH["agent-hook gates<br/>pre-bootstrap + environment"]
```

The plugin is **skills-only by default** — it bundles no credentials. The
Buildkite MCP server is documented and optional (see [MCP](#live-debugging-with-mcp)).

---

## What's inside

| Skill | For | What it does |
|-------|-----|--------------|
| `buildkite-plugin-bootstrap` | Plugin devs | Scaffolds a complete plugin repo (plugin.yml, hooks, tests, CI) — **Bash, Docker, Go, or container** style, via an executable generator. |
| `buildkite-plugin-dev` | Plugin devs | Env-var mapping, hook architecture & order, `plugin.yml` schema; 4 plugin templates; command-builder, stateful/backend, `buildkite-agent` CLI, registry-auth and advanced patterns. |
| `buildkite-plugin-testing` | Plugin devs | Bats, `plugin-tester`/`plugin-linter`, shellcheck, command stubbing, layered Go testing, plugin CI. |
| `buildkite-plugin-security` | Plugin devs | **Security audit + scanner** for plugin code: injection, secret leakage, supply chain, privilege, TLS. |
| `pipeline-architecture` | DevOps | Dynamic pipelines, DAGs, matrix, retries, concurrency, queues; **`--dry-run` validation**; a secure-by-default **setup guide** + starter. |
| `pipeline-security` | DevOps | **Security audit + scanner** for pipelines & agents: secrets, OIDC, plugin pinning, **agent-hook gates** (`pre-bootstrap`), signed pipelines, untrusted-PR safety. |
| `buildkite-mcp-debugging` | Both | Inspect live builds/logs via the Buildkite MCP server; real-time docs verification. |

Each skill bundles `reference/` deep-dives and `templates/` you can copy.

---

## Which skill do I need?

```mermaid
flowchart TD
  Q{"What do you want to do?"}
  Q -->|"Start a new plugin"| A["buildkite-plugin-bootstrap"]
  Q -->|"Write or debug plugin code"| B["buildkite-plugin-dev"]
  Q -->|"Test a plugin"| C["buildkite-plugin-testing"]
  Q -->|"Security-audit a plugin"| D["buildkite-plugin-security"]
  Q -->|"Design or validate a pipeline"| E["pipeline-architecture"]
  Q -->|"Security-audit a pipeline or agent"| F["pipeline-security"]
  Q -->|"Why did a build fail?"| G["buildkite-mcp-debugging"]
```

Skills activate **automatically** when your prompt matches them — you rarely need
to name one.

---

## Install

This repo is a Claude Code plugin distributed via its own marketplace.

```text
# In Claude Code:
/plugin marketplace add hasithaishere/buildkite-developer-toolkit
/plugin install buildkite-developer-toolkit@buildkite-developer-toolkit
```

Or test locally without installing:

```bash
claude --plugin-dir /path/to/buildkite-developer-toolkit
```

You can also invoke a user-facing skill directly, e.g.:

```text
/buildkite-developer-toolkit:buildkite-plugin-bootstrap my-plugin bash
```

---

## Quick starts

**Bootstrap a new plugin** (Bash · Docker · Go · container)
```bash
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh slack-notify   bash
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh run-in-docker  docker
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh metrics-report go        # compiled binary + GoReleaser
bash skills/buildkite-plugin-bootstrap/scripts/scaffold.sh test-report    container # plugin packaged as a Docker image
```

**Security review** (scanners exit non-zero on HIGH findings — wire into CI)
```bash
bash skills/buildkite-plugin-security/scripts/scan-plugin.sh   ./my-plugin-buildkite-plugin
bash skills/pipeline-security/scripts/scan-pipeline.sh         .
```

**Design + validate a pipeline**
```bash
buildkite-agent pipeline upload .buildkite/pipeline.yml --dry-run
```

Or just ask Claude: *"Bootstrap a Buildkite plugin called slack-notify in Go,"*
or *"Do a full security review of this pipeline."*

---

## Plugin development

### Choosing a style

```mermaid
flowchart TD
  S{"What does the plugin do?"}
  S -->|"Lightweight host-side shell"| BA["Bash<br/>templates/bash-plugin"]
  S -->|"Run the build command in a container"| DO["Docker<br/>templates/docker-plugin"]
  S -->|"Heavy logic that deserves real tests"| GO["Compiled Go<br/>templates/go-plugin"]
  S -->|"Needs a runtime not on every agent"| CO["Containerized tool<br/>templates/containerized-tool-plugin"]
```

> "Docker" = wrap the **user's** command in a container. "Containerized tool" =
> ship the **plugin's own** logic as an image. They are different things.

### How the Buildkite agent runs plugin hooks

The agent maps each `plugins:` config into `BUILDKITE_PLUGIN_<NAME>_*` env vars,
then runs the lifecycle hooks in order:

```mermaid
flowchart LR
  ENV["environment"] --> PRC["pre-checkout"] --> CO["checkout"] --> POC["post-checkout"]
  POC --> PRE["pre-command"] --> CMD["command"] --> POCM["post-command"]
  POCM --> PRA["pre-artifact"] --> POA["post-artifact"] --> PE["pre-exit (always runs)"]
```

The `buildkite-plugin-dev` skill ships **11 references** (env-var mapping, hooks,
`plugin.yml` schema, command-builder, `lib/` structure, stateful/backend,
`buildkite-agent` CLI, containerized-tool, registry-auth, advanced schema,
compiled-binary) and **4 templates** — all `shellcheck`-clean with passing
`bats`/`go` tests.

---

## Pipeline setup (secure by default)

Follow `pipeline-architecture/reference/secure-setup-guide.md` (a 10-step
walkthrough) and start from `templates/secure-starter-pipeline.yml`. The starter
encodes this DAG — pinned plugins, queue isolation, OIDC deploy, approval +
concurrency:

```mermaid
flowchart TD
  B["build<br/>queue: build"] --> T["tests matrix<br/>queue: test"]
  B --> SEC["security scan<br/>queue: test"]
  T --> AP{"block: approve prod?<br/>branch: main"}
  SEC --> AP
  AP --> D["deploy prod<br/>queue: deploy · OIDC · concurrency_group"]
```

Principles: lean **dynamic upload** entrypoint, explicit `key`/`depends_on` DAG,
**pin every plugin**, **OIDC over static secrets**, isolate trust by
queue/cluster, protect deploys with approval + concurrency, and validate with
`--dry-run` + the security scanner in CI.

---

## Security

Security is a first-class, **active** capability — not just advice. Two scanners
do static analysis and drive external tools, gating CI on HIGH findings:

```mermaid
flowchart TD
  C["Plugin or pipeline code"] --> SC["scan-plugin.sh / scan-pipeline.sh"]
  SC --> ST["Static checks<br/>injection · secrets · supply chain<br/>privilege · TLS · filesystem"]
  SC --> EX["External scanners (if installed)<br/>shellcheck · gitleaks · hadolint<br/>gosec · govulncheck · trivy"]
  ST --> R["Findings: HIGH / MED / LOW"]
  EX --> R
  R -->|"HIGH present"| FAIL["exit 1 — block merge"]
  R -->|"clean"| PASS["exit 0 — ship"]
```

### Agent hooks as a security gate

The strongest control is on the **agent**, where pipeline authors can't override
it. The bundled `pre-bootstrap` gate (in
`pipeline-security/templates/agent-hooks/`) rejects non-compliant jobs *before*
any code is checked out:

```mermaid
flowchart TD
  J["New job arrives"] --> PB{"pre-bootstrap hook<br/>parses $BUILDKITE_ENV_FILE"}
  PB -->|"repo + plugins + command allow-listed"| OK["✅ Proceed: checkout & run"]
  PB -->|"not allow-listed"| NO["⛔ Reject job — exit 1"]
```

It **parses** `$BUILDKITE_ENV_FILE` (never `source`s it — that would execute
attacker-influenced values). Paired with `no-local-hooks`, `no-command-eval`,
allowed-plugins, and **signed pipelines**, it locks down what an agent will run.
See `pipeline-security/reference/agent-hooks-security.md`.

---

## Live debugging with MCP

The plugin ships **no credentials**. To let Claude read your real builds/logs,
add the remote Buildkite MCP server once:

```bash
# Read-only is recommended for debugging:
claude mcp add --transport http buildkite-ro https://mcp.buildkite.com/mcp/readonly \
  --header "X-Buildkite-Toolsets: user,pipelines,builds,agents"

# Full access (create/update pipelines, trigger builds):
claude mcp add --transport http buildkite https://mcp.buildkite.com/mcp
```

The remote server authenticates via OAuth on first use. A ready-to-copy
`.mcp.json.example` is included if you prefer project-level config.

---

## Patterns captured

The `buildkite-plugin-dev` references are distilled from the best real-world
plugins — each contributing a distinct archetype:

| Source plugin | Pattern | Reference |
|---------------|---------|-----------|
| _(Buildkite docs)_ | env-var mapping, hooks & order, `plugin.yml` schema | `env-var-mapping`, `hooks`, `plugin-yml-schema` |
| `docker-compose` | `lib/` helpers, `commands/` dispatch, stub testing | `bash-plugin-structure` |
| `docker` | `args+=()` command builder, `is_true`, UID/GID + env propagation | `building-commands` |
| `monorepo-diff` | compiled-Go downloader-shim + GoReleaser | `compiled-binary-plugins` |
| `cache` | stateful restore/save, pluggable backends, key templating | `stateful-and-backend-plugins` |
| `test-summary` | `buildkite-agent` CLI (annotate/artifact/meta-data), image packaging | `buildkite-agent-cli`, `containerized-tool-plugins` |
| `docker-login` + `ecr` | registry auth: env-hook login, `--password-stdin`, OIDC→ECR | `auth-and-registry-plugins` |

---

## CI & security automation

Two hardened GitHub Actions workflows run on every push/PR and on a weekly
schedule (`.github/workflows/`):

```mermaid
flowchart LR
  subgraph CI["ci.yml — quality gate"]
    L["shellcheck"] --- B["bats + go test"] --- D["dogfood scan-*.sh<br/>(fail on HIGH)"]
  end
  subgraph SEC["security.yml — security analysis"]
    GL["gitleaks (secrets)"] --- TR["trivy fs → SARIF"] --- HD["hadolint"] --- GO["gosec + govulncheck"] --- TK["toolkit scanners"]
  end
  TR --> TAB["GitHub Security tab<br/>(code scanning)"]
```

Hardening applied: **least-privilege `permissions`** (read-only by default;
`security-events: write` only where SARIF is uploaded), **fork-PR-safe** SARIF
uploads, `concurrency` cancellation, weekly `schedule`, and **Dependabot**
(`.github/dependabot.yml`) for GitHub Actions + the Go module.

**Recommended to also enable in repo settings** (one-click, no code):
- **Code scanning** (Security → Code scanning, e.g. CodeQL default setup) — also
  lets the Trivy SARIF appear in the Security tab. The upload is best-effort, so
  CI stays green even before you enable it (findings still print in the job log).
- **Secret scanning + push protection** (Security settings).
- **OpenSSF Scorecard** action for supply-chain posture, if desired.
- Branch protection requiring the CI + Security checks before merge.

> Best practice for maximum hardening: pin third-party actions to a full commit
> SHA (the workflows use stable tags + Dependabot, which can migrate them to
> SHAs).

## Accuracy & verification

Built against the official Buildkite docs and **verified end-to-end**:

- ✅ `shellcheck`-clean across every hook, `lib/*.bash`, scanner, and agent hook
- ✅ `bats` green: bash 11 · docker 6 · container 4 · agent-hooks 6; `go test` green
- ✅ all four scaffolder styles generate clean, passing output
- ✅ every template **self-scans 0/0/0** with the bundled security scanners
- ✅ all YAML/JSON valid; all cross-references resolve

Because Buildkite evolves, the skills also instruct Claude to **verify
version-sensitive details at runtime** against `buildkite.com/docs`. Treat
example plugin version tags (e.g. `docker#v5.11.0`) as placeholders — pin to
current stable tags.

To run the checks yourself:
```bash
shellcheck -s bash $(find skills -path '*/hooks/*' -o -name '*.sh' -o -name '*.bash')
( cd skills/buildkite-plugin-dev/templates/bash-plugin && bats tests/ )
bash skills/buildkite-plugin-security/scripts/scan-plugin.sh skills/buildkite-plugin-dev/templates/go-plugin
```

---

## Repository layout

```
buildkite-developer-toolkit/
├── .claude-plugin/
│   ├── plugin.json                # plugin manifest (v1.0.0)
│   └── marketplace.json           # makes it installable
├── skills/
│   ├── buildkite-plugin-bootstrap/   SKILL.md + scripts/scaffold.sh (4 styles)
│   ├── buildkite-plugin-dev/         SKILL.md + 11 reference/ + 4 templates/
│   ├── buildkite-plugin-testing/     SKILL.md
│   ├── buildkite-plugin-security/    SKILL.md + reference/ + scripts/scan-plugin.sh
│   ├── pipeline-architecture/        SKILL.md + reference/ (incl. secure-setup-guide) + templates/
│   ├── pipeline-security/            SKILL.md + reference/ + scripts/scan-pipeline.sh + templates/agent-hooks/
│   └── buildkite-mcp-debugging/      SKILL.md
├── .mcp.json.example              # optional MCP wiring (no secrets bundled)
├── README.md
└── LICENSE
```

---

## License

MIT — see [LICENSE](LICENSE).
