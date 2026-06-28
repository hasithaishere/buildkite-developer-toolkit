# Using the `buildkite-agent` CLI from a plugin

Plugins that surface results (test summaries, coverage, lint reports) or move
data between steps use the `buildkite-agent` CLI. The `test-summary` plugin is
the canonical example — it downloads test artifacts and posts a single
annotation. These commands run on the agent, inside any hook.

> Verify flags against the live docs:
> - annotate: https://buildkite.com/docs/agent/cli/reference/annotate
> - artifact: https://buildkite.com/docs/agent/cli/reference/artifact
> - meta-data: https://buildkite.com/docs/agent/cli/reference/meta-data

## Annotations — rich build-page output

```bash
# Create or REPLACE the annotation in a context:
buildkite-agent annotate "## :test_tube: 3 tests failed" \
  --style error --context test-summary

# Build markdown on stdin (common for generated reports):
generate_markdown | buildkite-agent annotate --style warning --context coverage

# APPEND to an existing context instead of replacing:
echo "- another note" | buildkite-agent annotate --append --context test-summary
```

Rules & facts:
- **Styles**: `default`, `info`, `warning`, `error`, `success`. Pick by severity.
- **`--context`** is the annotation's identity. Re-running with the same context
  **updates** that annotation; a new context adds a new one. Always set an
  explicit, plugin-specific context (e.g. your plugin name) so you don't clobber
  other plugins.
- **Body is CommonMark + GitHub Flavored Markdown.**
- **Size limit: 1 MiB per annotation body** (and max 10 ANSI/terminal blocks).
  For potentially large output, **truncate** and link to the full artifact
  rather than dumping everything.
- Use `--append` to accumulate across steps into one context.

## Artifacts — gather files across steps

```bash
# Upload (often in the build step):
buildkite-agent artifact upload "reports/**/*.xml"

# Download into the current dir (often in a later/reporting step), by glob:
buildkite-agent artifact download "reports/**/*.xml" .

# Scope to a specific step/build when needed:
buildkite-agent artifact download "junit-*.xml" . --step "tests" --build "$BUILDKITE_BUILD_ID"
```
A reporting plugin typically runs in `post-command` (or a dedicated step),
downloads the test reports by `artifact_path` glob, parses them, and annotates.

## Meta-data — small key/value state across steps

```bash
buildkite-agent meta-data set "release-version" "1.4.2"
version="$(buildkite-agent meta-data get "release-version" --default "dev")"
buildkite-agent meta-data exists "release-version"   # exit 0 if present
```
Use meta-data for small values (a computed version, a flag) shared between
steps/hooks — not large blobs (use artifacts for those).

## OIDC tokens
`buildkite-agent oidc request-token --audience <aud>` mints a short-lived token
for keyless cloud auth — see the `pipeline-security` skill.

## Reporting-plugin etiquette
- **Be non-fatal by default.** A summary/report plugin shouldn't fail the build;
  gate hard failure behind an opt-in like `fail-on-error: true`.
- **Handle "no input" gracefully** — if no artifacts matched, post a short note
  (or nothing) and exit 0.
- **One context per concern** so re-runs update in place.
