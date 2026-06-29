# Compiled-binary plugins (the Go pattern)

The most robust, widely-used Buildkite plugins (e.g.
`buildkite-plugins/monorepo-diff-buildkite-plugin`) are **not** pure Bash. The
real logic is a **compiled binary** (typically Go), and the plugin's hook is a
thin shell **"downloader shim"** that fetches and runs the right binary for the
agent. Capture this pattern when the plugin is non-trivial (parsing, generating
pipelines, network calls, anything you'd hate to maintain in Bash).

> Reference implementation:
> https://github.com/buildkite-plugins/monorepo-diff-buildkite-plugin

## Why compile instead of Bash

- **Testability** — real unit tests (`go test`) instead of fragile Bash.
- **Maintainability** — types, structs, real error handling.
- **Performance** — no fork-heavy shell loops.
- **Portability** — one codebase, cross-compiled for every agent OS/arch.

The trade-off is a build/release step (GoReleaser) and the shim. For simple
plugins, a Bash hook is still the right call — see `templates/bash-plugin`.

## The architecture

```
your-plugin-buildkite-plugin/
├── plugin.yml
├── hooks/command          # thin shim: resolve → download → verify → exec
├── main.go                # entry point; reads BUILDKITE_PLUGIN_* env vars
├── *.go                   # real logic, split by concern (pipeline.go, ...)
├── *_test.go              # go unit tests
├── go.mod
├── .goreleaser.yml        # cross-compile + publish binaries to GH releases
├── tests/*.bats           # hook-level tests
├── e2e/                   # optional end-to-end tests
├── examples/              # runnable usage examples
└── .buildkite/pipeline.yml
```

See `templates/go-plugin/` for a complete, compiling example (all of the below
is implemented there and verified with `go test` + `shellcheck`).

## The downloader shim (`hooks/command`)

The shim is the transferable gem. It must, in order:

1. **Detect OS/arch** with `uname -s` / `uname -m`, normalizing aliases
   (`x86_64|amd64→amd64`, `aarch64|arm64→arm64`, `ppc64le`). Produce
   `linux_amd64`, `darwin_arm64`, etc.
2. **Check a cache** keyed by version+arch so repeat builds don't re-download.
3. **Download** `https://github.com/<repo>/releases/download/<version>/<binary>_<os>_<arch>`
   with **retries** (3×, 5s apart) and support for **either `curl` or `wget`**.
4. **Verify checksum** (optional, on by default): download `checksums.txt`,
   extract the expected SHA256 for this binary, compare with `sha256sum`/`shasum`.
   Treat a *missing* checksum entry as a skippable warning (graceful), but a
   *mismatch* as a hard failure.
5. **Fallback**: if `download: false`, find the binary on `PATH` and exec that
   (lets users vendor their own / air-gapped agents).
6. **`chmod +x`** and **`exec`** the binary, forwarding `"$@"`.

Pin `VERSION` in the shim (or derive from the plugin ref) so a build always
runs a known binary — never "latest".

## Releasing with GoReleaser

`.goreleaser.yml` cross-compiles for every agent platform and publishes to
GitHub releases. Key choices (see `templates/go-plugin/.goreleaser.yml`):

- `env: [CGO_ENABLED=0]` — static binaries, no libc surprises.
- `goos`/`goarch` matrix covering your fleet (linux/darwin × amd64/arm64 at
  minimum; add `ppc64le`, BSDs as needed).
- `binary` / archive `name_template: "{{ .ProjectName }}_{{ .Os }}_{{ .Arch }}"`
  so the shim can predict the filename.
- `archives: formats: [binary]` — ship the **raw binary**, not a tarball, so the
  shim downloads one file.
- `checksum: { name_template: checksums.txt, algorithm: sha256 }` — the file the
  shim verifies against.

Release in CI on a tag: `goreleaser release --clean`. Test locally with
`goreleaser build --snapshot --clean`.

## Robustness patterns worth copying

- **Graceful validation / skip-with-warning.** When generating steps from
  config, validate each one and *skip invalid entries with a logged warning*
  rather than failing the whole upload. (monorepo-diff does this.)
- **Backward-compatible aliases.** Accept old and new key names
  (`artifact_paths` *and* `artifacts`) so config upgrades don't break users.
- **Config struct + injected `getenv`.** Parse env into a typed struct via an
  injected `getenv func(string) string` so tests are hermetic (no real env).
- **Layered tests.** `go test` for logic, `bats` for the hook, `e2e/` for the
  whole flow.

## When NOT to use this
Single-purpose hooks (export a var, wrap a command) — a Bash or Docker plugin is
simpler and has no release pipeline. Reach for compiled binaries when logic
complexity or testability justifies the build step.
