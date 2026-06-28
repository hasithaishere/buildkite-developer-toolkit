# Secure & optimised Buildkite pipeline setup (end-user guide)

A step-by-step path from zero to a pipeline that is **secure by default** and
**fast**. Each step lists the *why*. Use the starter at
`templates/secure-starter-pipeline.yml` and validate with
`pipeline-security/scripts/scan-pipeline.sh`.

## 0. Prerequisites & trust model (read first)
- Decide which work is **trusted** (your team's branches) vs **untrusted**
  (fork/PR builds). They must not share secrets or privileged agents.
- Self-hosted agents are privileged infrastructure — harden them (step 9).

## 1. Create a lean, dynamic entrypoint
Keep `.buildkite/pipeline.yml` tiny and generate the real steps at runtime, so
logic lives in code and can be computed from the diff/branch.
```yaml
steps:
  - label: ":pipeline: upload"
    command: ".buildkite/pipeline.sh | buildkite-agent pipeline upload"
    agents: { queue: "default" }
```
*Why:* configuration-as-code, smaller blast radius, monorepo-friendly.

## 2. Build a clean DAG with explicit keys
Give every step a `key`; wire dependencies with `depends_on`. Avoid relying on
order or unnecessary `wait` barriers.
*Why:* safe parallelism + readable intent. (See `step-patterns.md`.)

## 3. Target queues explicitly; isolate trust
Put `agents: { queue: "…" }` on every step. Use separate queues/clusters for
build/test vs **deploy**, and for **untrusted** PR work.
*Why:* a compromised test job can't reach deploy credentials.

## 4. Pin every plugin
Reference plugins as `org/name#v1.2.3` (tag) or a commit SHA — never unpinned or
`#main`.
*Why:* a moved tag is remote code execution on your agents.

## 5. Secrets via OIDC, never inline
- No secrets in YAML, `env:`, or `command` strings.
- Prefer **OIDC**: `buildkite-agent oidc request-token --audience …` →
  `AssumeRoleWithWebIdentity`; bind the cloud trust policy to org/pipeline/branch
  claims.
- Otherwise fetch at runtime from a secrets manager in an `environment`/
  `pre-command` hook. (See `pipeline-security`.)
*Why:* short-lived, least-privilege, nothing to leak.

## 6. Make untrusted (fork/PR) builds safe
- Gate secret/deploy steps with `if:` excluding third-party PRs, or route them to
  a credential-free queue.
- Require a `block` approval before any privileged step on untrusted input.
*Why:* PRs can run attacker code.

## 7. Optimise: matrix, parallelism, caching, fail-fast
- `matrix` for combinations; `parallelism` to shard slow suites.
- Cache dependencies (see `buildkite-plugin-dev/reference/stateful-and-backend-plugins.md`)
  with keys scoped by lockfile checksum + restore-keys fallback.
- `soft_fail` only for genuinely non-blocking checks; `timeout_in_minutes` to cap
  runaways; auto-`retry` only known-transient exit codes.
*Why:* fast feedback without hiding real failures.

## 8. Protect deploys
- `concurrency_group` + `concurrency: 1` so two builds can't deploy at once.
- A `block` approval and a dedicated hardened `deploy` queue.
*Why:* no racing/unauthorised deploys.

## 9. Harden the agents (ops side)
- Install the `pre-bootstrap` + `environment` allow-list gates from
  `pipeline-security/templates/agent-hooks/`.
- Set `no-local-hooks` (so repos can't bypass policy), and `no-command-eval` /
  `no-plugins` where feasible.
- Enable **signed pipelines** so agents reject tampered/smuggled steps.
- Run ephemeral agents; clean the checkout between jobs; least-privilege host IAM.
*Why:* the agent enforces what it will run, regardless of pipeline authors.

## 10. Validate, scan, and gate in CI
```bash
buildkite-agent pipeline upload .buildkite/pipeline.yml --dry-run   # structure
bash pipeline-security/scripts/scan-pipeline.sh .                   # security
```
Add both to the pipeline's own CI so regressions fail the build.
*Why:* catch mistakes before they merge.

## Secure-by-default checklist
- [ ] Lean dynamic-upload entrypoint; explicit `key`/`depends_on` DAG.
- [ ] Every step targets a queue; trust levels isolated by queue/cluster.
- [ ] All plugins pinned to a tag/SHA.
- [ ] No secrets in YAML; OIDC or runtime secret fetch; redaction on.
- [ ] Fork/PR builds can't reach secrets/deploy; approval before privileged steps.
- [ ] Deploys use `concurrency_group` + approval on a hardened queue.
- [ ] Agents run `pre-bootstrap`/allow-list hooks, `no-local-hooks`, signed pipelines.
- [ ] `--dry-run` + `scan-pipeline.sh` run in CI and gate merges.
- [ ] Caching + matrix/parallelism tuned; timeouts and scoped retries set.
