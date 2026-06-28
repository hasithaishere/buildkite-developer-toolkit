# Validating & debugging pipelines

## Dry-run validation (before upload)

`buildkite-agent pipeline upload --dry-run` parses your pipeline and prints the
fully-rendered steps **without** uploading them. This is the fastest way to
catch YAML errors, bad interpolation, and structural mistakes.

```bash
# Validate a static file:
buildkite-agent pipeline upload .buildkite/pipeline.yml --dry-run

# Validate a dynamically-generated pipeline:
.buildkite/pipeline.sh | buildkite-agent pipeline upload --dry-run
```

Notes:
- `--dry-run` performs env-var interpolation. Use `--no-interpolation` to keep
  `$VAR` literal (e.g. when the variable is meant for runtime, not upload time).
- Emit `--format json` to inspect the exact serialized steps the agent would
  create.
- Capturing the rendered pipeline as a build artifact gives you an auditable,
  replayable copy:
  ```bash
  .buildkite/pipeline.sh > pipeline.generated.yml
  buildkite-agent artifact upload pipeline.generated.yml
  buildkite-agent pipeline upload pipeline.generated.yml
  ```

## Validating without an agent

If you only need YAML well-formedness and basic shape locally (no Buildkite
agent installed), lint the YAML and sanity-check keys:

```bash
# Well-formed YAML?
python3 -c "import sys,yaml; yaml.safe_load(open('.buildkite/pipeline.yml'))" \
  && echo "YAML OK"
```
This does NOT validate Buildkite semantics — prefer `--dry-run` when an agent or
the Buildkite CLI is available.

## Common upload errors and causes
- **"Failed to parse"** — invalid YAML (indentation, tabs, unquoted `:`/`@`).
- **Unexpected interpolation** — `$VAR` expanded at upload time; use
  `--no-interpolation` or escape as `$$VAR`.
- **Steps run in the wrong order** — missing `depends_on`; add `key` +
  `depends_on` instead of relying on order.
- **"matrix value not allowed here"** — you used `{{matrix.x}}` in `key` or
  `concurrency_group` (not permitted).

## Debugging a real failing build
Use the `buildkite-mcp-debugging` skill to pull the failing build, its steps,
and logs from the live Buildkite API and pinpoint which step/hook failed.
