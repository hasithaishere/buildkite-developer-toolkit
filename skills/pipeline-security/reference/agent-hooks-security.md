# Using Buildkite agent hooks as security controls

Agent hooks are the **strongest** Buildkite security lever: they live on the
agent (in `hooks-path`), so pipeline authors and repos cannot override or bypass
them. Use them to enforce policy *before* untrusted code runs.

> Docs: https://buildkite.com/docs/agent/hooks ·
> https://buildkite.com/docs/agent/v3/securing
> Runnable, tested examples: `templates/agent-hooks/` (pre-bootstrap +
> environment allow-list gates, with bats tests).

## Hook trust levels (know who controls the code)
| Hook source | Location | Trust |
|-------------|----------|-------|
| **Agent hooks** | agent `hooks-path` | Trusted — host/ops controlled. Enforce policy here. |
| **Repo hooks** | `.buildkite/hooks/*` in the repo | **Untrusted** on fork/PR builds — it's repo code. |
| **Plugin hooks** | each plugin's `hooks/` | Untrusted — third-party/PR-influenced code. |

Disable repo/local hooks where they could evade policy: **`no-local-hooks`**.

## `pre-bootstrap` — the gatekeeper (self-hosted agents)
Runs **before checkout and before env vars are loaded**, and can **reject a job**
by exiting non-zero. This is where you allow-list repositories, commands, and
plugins.

Critical detail: because env vars aren't loaded yet, read the *proposed* job env
from **`$BUILDKITE_ENV_FILE`** — and **parse it, never `source` it** (sourcing
would execute attacker-influenced values in your trusted hook):

```bash
get() { grep -E "^$1=" "$BUILDKITE_ENV_FILE" | head -n1 | cut -d= -f2- || true; }
repo="$(get BUILDKITE_REPO)"; plugins="$(get BUILDKITE_PLUGINS)"
[[ "$repo" =~ $ALLOWED_REPOS_RE ]] || { echo "rejected: $repo" >&2; exit 1; }
```
See `templates/agent-hooks/pre-bootstrap` for the full gate (repo + plugin
allow-list + dangerous-command block), and its tests.

## `environment` (agent) — defence in depth
By this phase `BUILDKITE_PLUGINS` is exported, so re-check the plugin allow-list
there too (`templates/agent-hooks/environment`). Belt-and-suspenders with
`pre-bootstrap`.

## Other agent hardening settings
- **`no-command-eval`** — only run checked-in scripts, not arbitrary commands
  (no effect if you ship a custom command hook).
- **`no-plugins`** — disable plugins entirely on the most sensitive agents.
- **`no-local-hooks`** — stop repos from adding hooks that bypass your policy.
- **Signed pipelines** — agents verify each step's signature and refuse tampered
  or smuggled steps.
- **Secret redaction** — the agent redacts env vars matching configured patterns
  (`*_PASSWORD`, `*_SECRET`, `*_TOKEN`, …) and OIDC tokens (agent ≥ 3.104.0);
  treat as a backstop.

## How to deploy these
1. Put `pre-bootstrap` and `environment` in the agent's `hooks-path` (e.g.
   `/etc/buildkite-agent/hooks/`), `chmod +x`.
2. Set the allow-list regexes (`ALLOWED_REPOS_RE`, `ALLOWED_PLUGINS_RE`) for your
   org, or edit the defaults.
3. Set `no-local-hooks=true` (and `no-command-eval=true` / `no-plugins=true`
   where appropriate) in the agent config so policy can't be evaded.
4. Roll out to a canary queue first; rejected jobs fail fast with a clear reason.

## Self-check: does your setup follow this?
- [ ] Sensitive agents run a `pre-bootstrap` repo/command/plugin allow-list.
- [ ] The hook **parses** `$BUILDKITE_ENV_FILE` (doesn't `source` it).
- [ ] `no-local-hooks` set so repos can't bypass the policy.
- [ ] Plugin allow-list enforced (pre-bootstrap and/or environment hook).
- [ ] Signed pipelines enabled on shared/production agents.
- [ ] Arbitrary command eval disabled (`no-command-eval`) where feasible.
