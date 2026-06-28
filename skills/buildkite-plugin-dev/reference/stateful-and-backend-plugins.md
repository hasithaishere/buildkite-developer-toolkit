# Stateful (restore/save) & pluggable-backend plugins

Some plugins do work *around* the command in two phases — restore state before,
persist state after — and support multiple storage backends. The canonical
example is a **cache** plugin (e.g. `nienbo/cache-buildkite-plugin`). This page
captures that architecture.

> Reference: https://github.com/nienbo/cache-buildkite-plugin

## 1. The two-phase restore/save lifecycle

Use two hooks, not one:

| Phase | Hook | Job |
|-------|------|-----|
| **Restore** | `pre-command` | Fetch prior state (cache) before the build runs. A miss must be non-fatal. |
| **Save** | `post-command` *or* `pre-exit` | Persist new state after the build. Use `pre-exit` if you must save even when the command failed (`always`). |

```
hooks/
├── pre-command     # restore: resolve key → download → extract (miss = continue)
└── post-command    # save: archive → upload (gated by policy)
```

Design rules:
- **Restore must tolerate a miss** — print a notice and exit 0, never fail the
  build because the cache was empty.
- **Decide save policy explicitly**: only on the default branch
  (`upload-cache: default-branch-only`), skip on PRs (`pr: true`), or `always`.
  Don't blindly re-upload an unchanged cache.
- **Pass state between phases** via files in a known dir, the environment, or
  `buildkite-agent meta-data set/get` — not globals (the hooks are separate
  processes).
- **Idempotency & cleanup**: saving twice should be safe; expire old caches
  (`tarball.max` age).

## 2. Pluggable backend abstraction (strategy pattern in Bash)

Put each storage mechanism in its own file implementing the **same two
functions**, then dispatch by config:

```
lib/backends/
├── tarball.bash    # save_cache() / restore_cache() to a local dir
├── s3.bash         # save_cache() / restore_cache() via aws s3 cp
└── rsync.bash      # save_cache() / restore_cache() via rsync
```

```bash
# in a hook, after sourcing lib/plugin.bash:
backend="$(plugin_read_config BACKEND tarball)"
backend_file="$DIR/../lib/backends/${backend}.bash"
if [[ ! -f "$backend_file" ]]; then
  echo "+++ :boom: cache: unknown backend '${backend}'" >&2
  exit 1
fi
# shellcheck source=/dev/null
. "$backend_file"      # provides save_cache / restore_cache

restore_cache "$cache_key" "$paths"   # same call regardless of backend
```

Each backend defines:
```bash
# lib/backends/s3.bash
save_cache()    { :; }   # archive "$2" and push under key "$1"
restore_cache() { :; }   # pull key "$1" (or a restore-key) and extract to "$2"
```
This keeps the hook backend-agnostic and makes adding a backend a one-file
change — the same decoupling principle as `commands/` dispatch, applied to
storage.

## 3. Cache-key design

A good key changes exactly when the cache should. Support **template variables**
resolved at runtime:

- `{{ checksum 'package-lock.json' }}` — SHA of a lockfile; key changes when deps
  change. For a directory, hash a **sorted** file list so it's deterministic.
- `{{ runner.os }}` — never share binaries across OSes.
- `{{ git.branch }}` / `{{ git.commit }}` — scope per branch/commit.
- `{{ env.VAR }}` — include a tool version, etc.

```bash
# resolve {{ checksum 'f' }} → sha
resolve_checksum() {
  if [[ -d "$1" ]]; then
    find "$1" -type f -print0 | sort -z | xargs -0 sha1sum | sha1sum | awk '{print $1}'
  else
    sha1sum "$1" | awk '{print $1}'
  fi
}
```

**Restore-keys fallback** — when the exact key misses, try progressively looser
prefixes so you still get a *recent* cache instead of nothing:

```yaml
key: "v1-deps-{{ checksum 'package-lock.json' }}"
restore-keys:
  - "v1-deps-"          # any previous deps cache for this project
```
On restore, try `key` first, then each `restore-keys` prefix in order; the first
hit wins. This turns most lockfile bumps into a fast incremental update instead
of a cold cache.

## 4. Scoping & policy knobs worth offering
- `pr: true` — skip *saving* on pull requests (don't let forks poison caches).
- `upload-cache: default-branch-only` — only the trunk publishes caches.
- `always` / `continue_on_error` — save even on failure (use `pre-exit`).
- `pipeline-slug-override` — share one cache across related pipelines.
- A per-agent local layer to skip re-downloading an identical key.

## Checklist
- [ ] Restore in `pre-command`; miss is non-fatal.
- [ ] Save in `post-command` (or `pre-exit` for `always`), gated by policy.
- [ ] State passed via files / meta-data, not globals.
- [ ] Backends behind a uniform `save_cache`/`restore_cache` interface.
- [ ] Keys templated + deterministic; `restore-keys` fallback supported.
- [ ] PR / branch scoping to keep caches trustworthy.
