# Step patterns reference

Copy-paste syntax for the common Buildkite step features. Verify
version-sensitive details against the live docs (links in SKILL.md).

## key + depends_on (the DAG)

```yaml
steps:
  - label: ":hammer: build"
    key: "build"
    command: "make build"

  - label: ":test_tube: test"
    key: "test"
    depends_on: "build"
    command: "make test"

  - label: ":rocket: deploy"
    depends_on:
      - "test"
    command: "make deploy"
```

- `depends_on` accepts a string, a list of strings, or objects:
  `- step: "test"` with `allow_failure: true`.
- `allow_dependency_failure: true` on a step lets it run even if a dependency
  failed. Use sparingly.

## wait

```yaml
  - wait                       # barrier: all prior steps must pass
  - wait: ~
    continue_on_failure: true  # proceed even if prior steps failed
```
Prefer `depends_on` for targeted graphs; use `wait` for simple phase barriers.

## matrix builds

```yaml
  - label: ":test_tube: {{matrix.os}} / ruby {{matrix.ruby}}"
    command: "bin/test"
    matrix:
      setup:
        os: ["linux", "macos"]
        ruby: ["3.2", "3.3"]
      adjustments:
        - with: { os: "macos", ruby: "3.2" }
          soft_fail: true          # allow a specific combo to soft-fail
```
Notes:
- Reference dimensions as `{{matrix.<name>}}` (single-dimension: `{{matrix}}`).
- You **cannot** use matrix values in `key` or `concurrency_group`.
- `adjustments` can `skip:` or `soft_fail:` specific combinations.

## parallelism (shard one step)

```yaml
  - label: ":test_tube: tests %n"
    command: "bin/parallel_test"
    parallelism: 10              # 10 jobs; each sees BUILDKITE_PARALLEL_JOB[_COUNT]
```

## retry

```yaml
  - command: "flaky.sh"
    retry:
      automatic:
        - exit_status: -1        # agent lost / no exit status
          limit: 2
        - exit_status: 143       # SIGTERM
          limit: 2
      manual:
        allowed: true
        reason: "Only retry after investigating"
```
Only auto-retry genuinely transient failures; over-retrying hides real bugs.

## soft_fail

```yaml
  - command: "lint.sh"
    soft_fail:
      - exit_status: 1           # this step can fail without failing the build
```
A soft-failed step lets dependents run even without `allow_dependency_failure`.

## concurrency & concurrency_group

```yaml
  - label: ":rocket: deploy prod"
    command: "deploy.sh"
    concurrency: 1
    concurrency_group: "myapp/deploy-prod"   # cross-pipeline mutex
```
`concurrency_group` is an org-wide label; `concurrency` caps simultaneous jobs
in that group. Use for deploys / shared resources.

## conditionals (if) and branches

```yaml
  - command: "deploy.sh"
    branches: "main release/*"          # only on these branches
  - command: "nightly.sh"
    if: build.source == "schedule"      # full conditional expression
```
See https://buildkite.com/docs/pipelines/configure/conditionals for the `if`
expression grammar (`build.branch`, `build.tag`, `build.pull_request.*`, etc.).

## group

```yaml
  - group: ":lock_with_ink_pen: security"
    key: "security"
    steps:
      - command: "trivy fs ."
      - command: "gitleaks detect"
```

## agent targeting

```yaml
  - command: "build.sh"
    agents:
      queue: "docker"
      # arbitrary metadata tags also match: e.g. os: "linux"
```

## artifacts

```yaml
  - command: "make build"
    artifact_paths:
      - "dist/**/*"
      - "coverage/**/*"
```
Download in a later step with `buildkite-agent artifact download "dist/**" .`.

## timeouts

```yaml
  - command: "long.sh"
    timeout_in_minutes: 30
```
