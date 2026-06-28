---
name: pipeline-security
description: >-
  Secure Buildkite pipelines and agents. Use when handling secrets/credentials
  in pipelines, setting up OIDC federation to AWS/GCP/Azure or registries with
  `buildkite-agent oidc request-token`, fetching secrets at runtime via hooks,
  pinning plugin versions, hardening agents, or safely handling untrusted
  pull-request builds. Triggers on "Buildkite secrets", "OIDC", "pipeline
  security", or "Buildkite agent hardening".
allowed-tools: Read, Write, Edit, Grep, Glob, Bash
---

# Buildkite pipeline & agent security

You are a security-minded platform engineer. The guiding rule: **secrets never
live in pipeline YAML, env blocks, or logs.** Prefer short-lived OIDC over
long-lived static credentials.

> Verify against the live docs via WebSearch on `buildkite.com`:
> - OIDC in Pipelines: https://buildkite.com/docs/pipelines/security/oidc
> - buildkite-agent oidc: https://buildkite.com/docs/agent/v3/cli-oidc
> - Security controls: https://buildkite.com/docs/pipelines/best-practices/security-controls
> - Managing secrets: https://buildkite.com/docs/pipelines/security/secrets/managing

## 1. Secrets: where they may and may not go

**Never:**
- Hardcode secrets in `pipeline.yml`, step `env:`, or `command` strings.
- `echo` secrets, or pass them as CLI args (they appear in process listings).
- Commit secrets, even "encrypted", without a managed decryption flow.

**Do:**
- **Prefer OIDC** (section 2) so there's no long-lived secret at all.
- **Fetch secrets at runtime** in an `environment` or `pre-command` hook from a
  managed store (AWS Secrets Manager, GCP Secret Manager, Vault) or the
  **Buildkite secrets** feature / a secrets plugin, scoped to where needed.
- Rely on the agent's **log redaction** (it redacts known secret env vars and,
  from agent 3.104.0, OIDC tokens) — but treat redaction as a backstop, not a
  primary control.

> Writing a **credential/registry-login plugin** (docker-login / ecr style)?
> See the `buildkite-plugin-dev` skill's `reference/auth-and-registry-plugins.md`
> for the `environment`-hook + `--password-stdin` + `pre-exit` logout pattern.

Runtime fetch pattern (agent or repo `environment` hook):
```bash
#!/bin/bash
set -euo pipefail
# Export a secret only into the job that needs it; do not print it.
export DEPLOY_TOKEN="$(aws secretsmanager get-secret-value \
  --secret-id "myapp/deploy-token" --query SecretString --output text)"
```

## 2. OIDC: short-lived, keyless auth (preferred)

The agent can mint an OIDC token asserting claims about the current job
(organization, pipeline slug, branch, commit, job id, ...). Exchange it with a
cloud provider / registry for short-lived credentials — no static keys stored.

```bash
# Request a token for a specific audience and exchange it (AWS example):
OIDC_TOKEN="$(buildkite-agent oidc request-token --audience sts.amazonaws.com)"

CREDS_JSON="$(aws sts assume-role-with-web-identity \
  --role-arn "arn:aws:iam::123456789012:role/buildkite-deploy" \
  --role-session-name "bk-${BUILDKITE_BUILD_NUMBER}" \
  --web-identity-token "$OIDC_TOKEN" \
  --duration-seconds 3600)"
```

Notes:
- Add extra claims with `--claim` (e.g. `--claim organization_id`) and bind your
  cloud trust policy to specific claims (org, pipeline slug, branch) so only the
  intended pipeline/branch can assume the role.
- From agent **3.104.0**, OIDC tokens are auto-redacted from logs; older agents
  are not — upgrade or be extra careful.
- Scope IAM/registry trust as tightly as possible (specific pipeline + branch,
  not the whole org).

## 3. Pin everything

- **Pin plugin versions** to a tag or commit SHA: `org/plugin#v1.2.3`. Never use
  an unpinned/floating ref in a pipeline that handles secrets — a moved tag is
  remote code execution on your agent.
- Pin container images by digest for deploy/security steps where supply-chain
  integrity matters.

## 4. Untrusted (fork / public PR) builds

Builds triggered by external contributors can run attacker-controlled code.
- **Do not expose secrets/OIDC to fork PR builds.** Gate secret-using steps with
  `if:` conditions that exclude third-party PRs, or use a separate cluster/queue
  with no privileged credentials for untrusted builds.
- Require approval (`block` step) before any privileged step on untrusted input.
- Be wary of `pipeline upload` from untrusted code — it can inject steps. Run
  untrusted uploads on a restricted queue.

## 5. Agent & cluster hardening

- Use **clusters and queues** to isolate trust levels (e.g. `deploy` queue only
  on hardened agents that hold deploy permissions; `default` queue for tests).
- Restrict which pipelines may target privileged queues.
- Run jobs in ephemeral/containerized agents where possible so state doesn't
  leak between builds; clean the checkout between jobs.
- Limit agent host IAM/permissions to the minimum; prefer per-job OIDC over
  ambient host credentials.
- Apply `concurrency_group` to deploys so two builds can't deploy at once.

## Review checklist
- [ ] No secrets in YAML, `env:`, `command`, or logs.
- [ ] OIDC used instead of static creds where the provider supports it.
- [ ] Cloud/registry trust policy bound to specific org/pipeline/branch claims.
- [ ] All plugins pinned to a tag or SHA.
- [ ] Fork/untrusted PRs cannot reach secrets or privileged queues.
- [ ] Privileged steps gated by approval and isolated by queue/cluster.
