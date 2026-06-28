# Advanced `plugin.yml` & config patterns

Patterns distilled from production plugins (notably
`monorepo-diff-buildkite-plugin`) for plugins with rich configuration. Start
from `reference/plugin-yml-schema.md`; this covers the harder cases.

## 1. Accept a setting as array OR object (`env`)

Production plugins often let `env` be either a list of `KEY=value` strings or a
map. In JSON Schema:

```yaml
configuration:
  properties:
    env:
      oneOf:
        - type: array
          items: { type: string }          # ["FOO=1", "BAR=2"]
        - type: object                       # { FOO: "1", BAR: "2" }
          additionalProperties: true
```
The agent flattens both forms into `BUILDKITE_PLUGIN_<NAME>_ENV_*` — handle both
shapes in code (array → `_0`,`_1`; object → `_<KEY>`).

For the common **scalar-or-list** case, JSON Schema's type-array shorthand is
terser than `oneOf` and is what cache-buildkite-plugin uses throughout:
```yaml
    restore-keys:
      type: [string, array]      # accept one key or many
    paths:
      type: [string, array]
    compress:
      type: [number, boolean]    # level 0-9, or just on/off
```

Real examples from `docker-buildkite-plugin`: `mount-ssh-agent` accepts a
**boolean or string** (enable, or a specific socket path), and `shell` accepts a
**boolean or array** (disable, or a custom shell + args). Model these with
`oneOf` so the linter accepts both forms:
```yaml
    mount-ssh-agent:
      oneOf: [{ type: boolean }, { type: string }]
    shell:
      oneOf: [{ type: boolean }, { type: array, items: { type: string } }]
```

## 2. Open-ended sub-objects with `additionalProperties`

`agents` accepts `queue` plus arbitrary metadata tags. Allow the known key and
permit extra string values:

```yaml
    agents:
      type: object
      properties:
        queue: { type: string }
      additionalProperties:
        type: string                         # os: linux, gpu: "true", ...
```
Use `additionalProperties: false` on the **top level** to catch typos, but allow
it on sub-objects that are intentionally open (like `agents`).

## 3. Deeply nested step configuration

monorepo-diff's `watch[].config` embeds a near-complete step schema (`command`,
`trigger`, `group`, `depends_on`, `if`, `soft_fail`, `notify`, `agents`,
`build`, `env`, `artifact_paths`...). When your plugin *generates pipeline
steps*, model the accepted step shape in the schema so the linter validates user
input:

```yaml
    watch:
      type: array
      items:
        type: object
        properties:
          path:
            oneOf:
              - { type: string }
              - { type: array, items: { type: string } }
          config:
            type: object
            properties:
              command: { type: string }
              trigger: { type: string }
              depends_on: {}
              soft_fail: {}
              agents: { type: object }
              # ...
      minItems: 1
    required: [watch]
```

## 4. Backward-compatible aliases

Never break existing users when renaming a setting. Accept both and prefer the
new one in code:

```yaml
    artifact_paths: { type: array, items: { type: string } }
    artifacts:      { type: array, items: { type: string } }   # legacy alias
```
```bash
artifacts="${PLUGIN_ARTIFACT_PATHS_0:-${PLUGIN_ARTIFACTS_0:-}}"
```

## 5. Graceful validation (skip-with-warning)

When iterating over user-provided entries to generate steps, validate each and
**skip the bad ones with a clear warning** instead of aborting the whole upload:

```go
for _, w := range cfg.Watch {
    if err := w.validate(); err != nil {
        log.Printf("skipping watch entry %q: %v", w.Path, err)
        continue
    }
    steps = append(steps, w.toStep())
}
```
This keeps one typo from failing an entire monorepo build — but log loudly so
the mistake is visible.

## 6. Shim-vs-binary settings

For compiled plugins, some settings are consumed by the **shim** (`download`,
`verify_checksum`, `binary_folder`) and some by the **binary** (everything
else). Document which is which in the README so users aren't surprised that
changing `download` doesn't reach the Go code.

## Checklist
- [ ] `additionalProperties: false` at top level (typo protection).
- [ ] Open sub-objects (`agents`) explicitly allow extra props.
- [ ] Multi-shape settings declared with `oneOf`.
- [ ] Legacy aliases preserved on rename.
- [ ] Generated-step config validated per-entry, skip-with-warning.
- [ ] Every setting documented in README with type + default.
