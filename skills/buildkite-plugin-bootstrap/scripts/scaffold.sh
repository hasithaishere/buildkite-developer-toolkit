#!/usr/bin/env bash
# Scaffold a new Buildkite plugin repository.
# Usage: scaffold.sh <plugin-name> <bash|docker|go|container> [target-dir]
set -euo pipefail

NAME="${1:-}"
STYLE="${2:-bash}"
TARGET="${3:-}"

if [[ -z "$NAME" ]]; then
  echo "usage: scaffold.sh <plugin-name> <bash|docker|go|container> [target-dir]" >&2
  exit 1
fi
case "$STYLE" in
  bash | docker | go | container) ;;
  *) echo "error: style must be bash|docker|go|container (got '$STYLE')" >&2; exit 1 ;;
esac

# Strip a trailing -buildkite-plugin if the user included it.
NAME="${NAME%-buildkite-plugin}"
[[ -z "$TARGET" ]] && TARGET="${NAME}-buildkite-plugin"

# Env-var prefix: uppercase, every non-alphanumeric -> underscore.
PREFIX="BUILDKITE_PLUGIN_$(printf '%s' "$NAME" | tr '[:lower:]' '[:upper:]' | sed 's/[^A-Z0-9]/_/g')"
# Human title: "slack-notify" -> "Slack Notify"
TITLE="$(printf '%s' "$NAME" | tr -- '-_' '  ' | awk '{for(i=1;i<=NF;i++){$i=toupper(substr($i,1,1)) substr($i,2)}}1')"
# Compiled-plugin identifiers.
BINARY="${NAME}-buildkite-plugin"
REPO="your-org/${BINARY}"
MODULE="github.com/${REPO}"
VERSION="v0.1.0"

if [[ -e "$TARGET" ]]; then
  echo "error: target '$TARGET' already exists" >&2
  exit 1
fi

echo "--- Scaffolding $STYLE plugin '$NAME' into $TARGET"
echo "    env-var prefix: ${PREFIX}_*"
mkdir -p "$TARGET"/{hooks,tests,.buildkite}
[[ "$STYLE" == "bash" ]] && mkdir -p "$TARGET/lib"
[[ "$STYLE" == "container" ]] && mkdir -p "$TARGET/bin"

# ---------------------------------------------------------------- plugin.yml
if [[ "$STYLE" == "bash" ]]; then
cat > "$TARGET/plugin.yml" <<YML
name: ${TITLE}
description: TODO describe what this plugin does.
author: https://github.com/your-org
requirements:
  - bash
configuration:
  properties:
    message:
      type: string
      description: TODO replace with your real settings.
  required:
    - message
  additionalProperties: false
YML
elif [[ "$STYLE" == "docker" ]]; then
cat > "$TARGET/plugin.yml" <<YML
name: ${TITLE}
description: TODO describe what this plugin does.
author: https://github.com/your-org
requirements:
  - bash
  - docker
configuration:
  properties:
    image:
      type: string
      description: Container image to run the command in.
    environment:
      type: array
      items:
        type: string
  required:
    - image
  additionalProperties: false
YML
elif [[ "$STYLE" == "go" ]]; then
cat > "$TARGET/plugin.yml" <<YML
name: ${TITLE}
description: A compiled (Go) plugin whose hook downloads a released binary.
author: https://github.com/your-org
requirements:
  - bash
configuration:
  properties:
    message:
      type: string
      description: TODO replace with your real settings.
    download:
      type: boolean
      description: Download the released binary. If false, use one on PATH.
      default: true
    verify_checksum:
      type: boolean
      description: Verify the binary's SHA256 against checksums.txt.
      default: true
    binary_folder:
      type: string
      description: Where to cache the downloaded binary.
  required:
    - message
  additionalProperties: false
YML
else  # container
cat > "$TARGET/plugin.yml" <<YML
name: ${TITLE}
description: A plugin packaged as a Docker image; the hook runs the image.
author: https://github.com/your-org
requirements:
  - bash
configuration:
  properties:
    message:
      type: string
      description: TODO replace with your real settings.
    image:
      type: string
      description: Override the packaged image (defaults to the released version).
    fail-on-error:
      type: boolean
      description: Fail the build if the tool errors (reporting plugins default false).
      default: false
    run-without-docker:
      type: boolean
      description: Run bin/run directly instead of via Docker.
      default: false
  additionalProperties: false
YML
fi

# ---------------------------------------------------------------- hooks/command
if [[ "$STYLE" == "bash" ]]; then
cat > "$TARGET/hooks/command" <<HOOK
#!/bin/bash
set -euo pipefail

DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "\$DIR/../lib/plugin.bash"

# shellcheck disable=SC2034  # consumed by helpers in lib/plugin.bash
PLUGIN_PREFIX="${PREFIX}"

message="\$(plugin_read_config MESSAGE "")"
if [[ -z "\$message" ]]; then
  echo "+++ :boom: ${NAME} plugin: 'message' is required" >&2
  exit 1
fi

echo "\$message"
HOOK
# Reusable BUILDKITE_PLUGIN_* helpers (from docker-compose-buildkite-plugin).
cat > "$TARGET/lib/plugin.bash" <<'LIB'
#!/bin/bash
# Reusable helpers for reading BUILDKITE_PLUGIN_* config. Set PLUGIN_PREFIX
# (e.g. BUILDKITE_PLUGIN_MY_PLUGIN) before calling.

plugin_read_config() {
  local var="${PLUGIN_PREFIX}_${1}"
  local default="${2:-}"
  echo "${!var:-$default}"
}

plugin_config_exists() {
  local var="${PLUGIN_PREFIX}_${1}"
  [[ -n "${!var+x}" ]]
}

prefix_read_list() {
  local prefix="$1"
  local parameter="${prefix}_0"
  if [[ -n "${!parameter:-}" ]]; then
    local i=0
    parameter="${prefix}_${i}"
    while [[ -n "${!parameter:-}" ]]; do
      echo "${!parameter}"
      i=$((i + 1))
      parameter="${prefix}_${i}"
    done
  elif [[ -n "${!prefix:-}" ]]; then
    echo "${!prefix}"
  fi
}

plugin_read_list() { prefix_read_list "${PLUGIN_PREFIX}_$1"; }

in_array() {
  local e
  for e in "${@:2}"; do [[ "$e" == "$1" ]] && return 0; done
  return 1
}

# Truthiness using the buildkite-plugins convention (true/on/1).
is_true() { [[ "${1:-}" =~ ^(true|on|1)$ ]]; }
LIB
elif [[ "$STYLE" == "docker" ]]; then
cat > "$TARGET/hooks/command" <<HOOK
#!/bin/bash
set -euo pipefail

image="\${${PREFIX}_IMAGE:-}"
if [[ -z "\$image" ]]; then
  echo "+++ :boom: ${NAME} plugin: 'image' is required" >&2
  exit 1
fi

env_args=()
i=0
while true; do
  var="${PREFIX}_ENVIRONMENT_\${i}"
  if [[ -z "\${!var+x}" ]]; then break; fi
  env_args+=( --env "\${!var}" )
  i=\$((i + 1))
done

echo "--- :docker: Running command in \${image}"
exec docker run --rm \\
  --volume "\${BUILDKITE_BUILD_CHECKOUT_PATH:-\$PWD}:/workdir" \\
  --workdir /workdir \\
  "\${env_args[@]}" \\
  "\${image}" \\
  /bin/sh -c "\${BUILDKITE_COMMAND}"
HOOK
elif [[ "$STYLE" == "go" ]]; then  # downloader-shim (verbatim + token substitution)
cat > "$TARGET/hooks/command" <<'SHIM'
#!/bin/bash
# Downloader-shim command hook for a compiled (Go) Buildkite plugin.
# Resolves the right released binary for the agent's OS/arch, downloads +
# caches + checksum-verifies it (with retries), or falls back to a binary on
# PATH, then execs it.
set -euo pipefail

REPO="@@REPO@@"
BINARY="@@BINARY@@"
VERSION="@@VERSION@@"

DOWNLOAD="${@@PREFIX@@_DOWNLOAD:-true}"
VERIFY_CHECKSUM="${@@PREFIX@@_VERIFY_CHECKSUM:-true}"
BINARY_FOLDER="${@@PREFIX@@_BINARY_FOLDER:-${TMPDIR:-/tmp}/bk-plugin-bin}"

log() { echo "~~~ ${BINARY}: $*"; }
die() { echo "+++ :boom: ${BINARY}: $*" >&2; exit 1; }

get_architecture() {
  local os arch
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  case "$(uname -m)" in
    x86_64 | amd64 | i686 | i386) arch="amd64" ;;
    arm64 | aarch64 | armv8*)     arch="arm64" ;;
    arm | armv7* | armv6*)        arch="arm64" ;;
    ppc64le)                      arch="ppc64le" ;;
    *) die "unsupported architecture: $(uname -m)" ;;
  esac
  printf '%s_%s' "$os" "$arch"
}

download_with_retry() {
  local url="$1" dest="$2" attempt=1 max=3
  while (( attempt <= max )); do
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL -o "$dest" "$url" && return 0
    elif command -v wget >/dev/null 2>&1; then
      wget -q -O "$dest" "$url" && return 0
    else
      die "neither curl nor wget is available"
    fi
    log "download failed (attempt ${attempt}/${max}), retrying in 5s..."
    sleep 5
    attempt=$(( attempt + 1 ))
  done
  return 1
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
  else die "no sha256 tool available"; fi
}

verify_checksum() {
  local file="$1" base="$2" sums expected actual
  sums="$(mktemp)"
  if ! download_with_retry "https://github.com/${REPO}/releases/download/${VERSION}/checksums.txt" "$sums"; then
    log "could not fetch checksums.txt; skipping verification"; rm -f "$sums"; return 0
  fi
  expected="$(awk -v b="$base" '$2 == b || $2 == "*"b {print $1}' "$sums" | head -n1)"
  rm -f "$sums"
  if [[ -z "$expected" ]]; then log "no checksum for ${base}; skipping"; return 0; fi
  actual="$(sha256_of "$file")"
  [[ "$actual" == "$expected" ]] || die "checksum mismatch for ${base}"
  log "checksum verified"
}

run_preinstalled() {
  local exe
  exe="$(command -v "$BINARY" || true)"
  [[ -n "$exe" ]] || die "download disabled and '${BINARY}' not found on PATH"
  log "using pre-installed ${exe}"
  exec "$exe" "$@"
}

main() {
  if [[ "$DOWNLOAD" != "true" ]]; then run_preinstalled "$@"; fi
  local arch base url dest
  arch="$(get_architecture)"
  base="${BINARY}_${arch}"
  dest="${BINARY_FOLDER}/${BINARY}_${VERSION}_${arch}"
  if [[ ! -x "$dest" ]]; then
    mkdir -p "$BINARY_FOLDER"
    url="https://github.com/${REPO}/releases/download/${VERSION}/${base}"
    log "downloading ${url}"
    download_with_retry "$url" "$dest" || die "failed to download ${url}"
    if [[ "$VERIFY_CHECKSUM" == "true" ]]; then verify_checksum "$dest" "$base"; fi
    chmod +x "$dest"
  else
    log "using cached ${dest}"
  fi
  exec "$dest" "$@"
}

main "$@"
SHIM
# Substitute tokens into the verbatim shim.
sed -i.bak \
  -e "s|@@REPO@@|${REPO}|g" \
  -e "s|@@BINARY@@|${BINARY}|g" \
  -e "s|@@VERSION@@|${VERSION}|g" \
  -e "s|@@PREFIX@@|${PREFIX}|g" \
  "$TARGET/hooks/command"
rm -f "$TARGET/hooks/command.bak"
else  # container: wrapper runs the plugin's own published image
cat > "$TARGET/hooks/command" <<'WRAP'
#!/bin/bash
set -euo pipefail

# Wrapper for a plugin packaged as a Docker image. Real logic is in bin/run,
# baked into the image. Agent credentials are passed in so the tool can call
# buildkite-agent (annotate/artifact).
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
is_true() { [[ "${1:-}" =~ ^(true|on|1)$ ]]; }

fail_on_error="${@@PREFIX@@_FAIL_ON_ERROR:-false}"
run_without_docker="${@@PREFIX@@_RUN_WITHOUT_DOCKER:-false}"
# Pin to the released version; never :latest in CI.
image="${@@PREFIX@@_IMAGE:-@@REPO@@:${PLUGIN_VERSION:-@@VERSION@@}}"

run_tool() {
  if is_true "$run_without_docker"; then
    "$DIR/../bin/run"
  else
    docker run --rm \
      -e BUILDKITE_BUILD_ID -e BUILDKITE_JOB_ID -e BUILDKITE_PLUGINS \
      -e BUILDKITE_AGENT_ID -e BUILDKITE_AGENT_ACCESS_TOKEN -e BUILDKITE_AGENT_ENDPOINT \
      -e HTTP_PROXY -e HTTPS_PROXY \
      -e "@@PREFIX@@_MESSAGE" \
      "$image"
  fi
}

# Reporting plugins are non-fatal by default.
if run_tool; then status=0; else status=$?; fi
if [[ "$status" -eq 0 ]]; then
  exit 0
elif is_true "$fail_on_error"; then
  exit "$status"
else
  echo "~~~ @@CONTEXT@@: tool exited ${status}; fail-on-error off, continuing"
  exit 0
fi
WRAP

cat > "$TARGET/bin/run" <<'RUN'
#!/bin/bash
set -euo pipefail
# The plugin's tool: baked into the image and runnable directly. Replace the
# body with your real logic. Requires buildkite-agent on PATH + agent env vars.
message="${@@PREFIX@@_MESSAGE:-No message provided}"
printf '## :memo: @@CONTEXT@@\n\n%s\n' "$message" \
  | buildkite-agent annotate --style info --context @@CONTEXT@@
RUN

cat > "$TARGET/Dockerfile" <<DOCKER
# Build & push on a tag so the wrapper can pull a pinned version:
#   docker build -t ${REPO}:${VERSION} . && docker push ${REPO}:${VERSION}
FROM alpine:3.20
RUN apk add --no-cache bash
# Provide buildkite-agent without 'curl | bash' (supply-chain risk): COPY a
# pinned binary, e.g.:
#   COPY --from=buildkite/agent:3 /usr/local/bin/buildkite-agent /usr/local/bin/
COPY bin/run /usr/local/bin/run
RUN chmod +x /usr/local/bin/run
RUN adduser -D -u 10001 plugin
USER plugin
ENTRYPOINT ["/usr/local/bin/run"]
DOCKER

sed -i.bak \
  -e "s|@@PREFIX@@|${PREFIX}|g" \
  -e "s|@@REPO@@|${REPO}|g" \
  -e "s|@@VERSION@@|${VERSION}|g" \
  -e "s|@@CONTEXT@@|${NAME}|g" \
  "$TARGET/hooks/command" "$TARGET/bin/run"
rm -f "$TARGET/hooks/command.bak" "$TARGET/bin/run.bak"
chmod +x "$TARGET/bin/run"
fi
chmod +x "$TARGET/hooks/command"

# ---------------------------------------------------------------- tests
if [[ "$STYLE" == "bash" ]]; then
cat > "$TARGET/tests/command.bats" <<BATS
#!/usr/bin/env bats

@test "prints the message" {
  export ${PREFIX}_MESSAGE="hello"
  run "\$PWD/hooks/command"
  [ "\$status" -eq 0 ]
  [ "\$output" = "hello" ]
}

@test "fails when message is missing" {
  run "\$PWD/hooks/command"
  [ "\$status" -eq 1 ]
  [[ "\$output" == *"'message' is required"* ]]
}
BATS
elif [[ "$STYLE" == "docker" ]]; then
cat > "$TARGET/tests/command.bats" <<BATS
#!/usr/bin/env bats

setup() {
  export BUILDKITE_COMMAND="echo hi"
  STUB_DIR="\$(mktemp -d)"
  printf '#!/bin/bash\necho "docker \$*"\n' > "\${STUB_DIR}/docker"
  chmod +x "\${STUB_DIR}/docker"
  export PATH="\${STUB_DIR}:\$PATH"
}
teardown() { rm -rf "\${STUB_DIR:-}"; }

@test "fails without an image" {
  run "\$PWD/hooks/command"
  [ "\$status" -eq 1 ]
  [[ "\$output" == *"'image' is required"* ]]
}

@test "runs docker with the image" {
  export ${PREFIX}_IMAGE="alpine:3"
  run "\$PWD/hooks/command"
  [ "\$status" -eq 0 ]
  [[ "\$output" == *"docker run"* ]]
  [[ "\$output" == *"alpine:3"* ]]
}
BATS
elif [[ "$STYLE" == "go" ]]; then  # bats smoke test for the shim's fallback path
cat > "$TARGET/tests/command.bats" <<BATS
#!/usr/bin/env bats

@test "fails clearly when download disabled and binary missing" {
  export ${PREFIX}_DOWNLOAD="false"
  PATH="/usr/bin:/bin" run "\$PWD/hooks/command"
  [ "\$status" -eq 1 ]
  [[ "\$output" == *"not found on PATH"* ]]
}
BATS
else  # container: stub docker + buildkite-agent
cat > "$TARGET/tests/command.bats" <<BATS
#!/usr/bin/env bats

setup() {
  STUB_DIR="\$(mktemp -d)"
  printf '#!/bin/bash\necho "docker \$*"\n' > "\${STUB_DIR}/docker"
  printf '#!/bin/bash\necho "buildkite-agent \$*"\n' > "\${STUB_DIR}/buildkite-agent"
  chmod +x "\${STUB_DIR}/docker" "\${STUB_DIR}/buildkite-agent"
  export PATH="\${STUB_DIR}:\$PATH"
}
teardown() { rm -rf "\${STUB_DIR:-}"; }

@test "default path runs the image and passes the agent token" {
  run "\$PWD/hooks/command"
  [ "\$status" -eq 0 ]
  [[ "\$output" == *"docker run --rm"* ]]
  [[ "\$output" == *"-e BUILDKITE_AGENT_ACCESS_TOKEN"* ]]
}

@test "run-without-docker executes the tool which annotates" {
  export ${PREFIX}_RUN_WITHOUT_DOCKER="true"
  run "\$PWD/hooks/command"
  [ "\$status" -eq 0 ]
  [[ "\$output" == *"buildkite-agent annotate"* ]]
}

@test "non-fatal by default when the tool fails" {
  printf '#!/bin/bash\nexit 1\n' > "\${STUB_DIR}/docker"
  run "\$PWD/hooks/command"
  [ "\$status" -eq 0 ]
  [[ "\$output" == *"continuing"* ]]
}

@test "fail-on-error propagates the exit code" {
  printf '#!/bin/bash\nexit 7\n' > "\${STUB_DIR}/docker"
  export ${PREFIX}_FAIL_ON_ERROR="true"
  run "\$PWD/hooks/command"
  [ "\$status" -eq 7 ]
}
BATS
fi

# ---------------------------------------------------------------- Go sources
if [[ "$STYLE" == "go" ]]; then
cat > "$TARGET/go.mod" <<GOMOD
module ${MODULE}

go 1.21
GOMOD

cat > "$TARGET/main.go" <<'GOMAIN'
// Command @@BINARY@@ is the compiled core of a Buildkite plugin. The
// hooks/command shim downloads and execs this binary. It reads config from the
// @@PREFIX@@_* environment variables the agent sets from the pipeline YAML.
package main

import (
	"fmt"
	"os"
)

const envPrefix = "@@PREFIX@@_"

type config struct {
	Message string
}

func loadConfig(getenv func(string) string) (config, error) {
	c := config{Message: getenv(envPrefix + "MESSAGE")}
	if c.Message == "" {
		return config{}, fmt.Errorf("'message' is required")
	}
	return c, nil
}

func run(getenv func(string) string) int {
	c, err := loadConfig(getenv)
	if err != nil {
		fmt.Fprintf(os.Stderr, "+++ :boom: @@BINARY@@: %v\n", err)
		return 1
	}
	fmt.Fprintln(os.Stdout, c.Message)
	return 0
}

func main() { os.Exit(run(os.Getenv)) }
GOMAIN

cat > "$TARGET/main_test.go" <<'GOTEST'
package main

import "testing"

func fakeEnv(m map[string]string) func(string) string {
	return func(k string) string { return m[k] }
}

func TestLoadConfigRequiresMessage(t *testing.T) {
	if _, err := loadConfig(fakeEnv(nil)); err == nil {
		t.Fatal("expected error when message is missing")
	}
}

func TestLoadConfigReadsMessage(t *testing.T) {
	c, err := loadConfig(fakeEnv(map[string]string{envPrefix + "MESSAGE": "hi"}))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if c.Message != "hi" {
		t.Fatalf("got %q, want %q", c.Message, "hi")
	}
}
GOTEST

cat > "$TARGET/.goreleaser.yml" <<'GOREL'
version: 2
project_name: @@BINARY@@
builds:
  - env: [CGO_ENABLED=0]
    goos: [linux, darwin, freebsd, netbsd, openbsd]
    goarch: [amd64, arm64, ppc64le, "386"]
    ignore:
      - { goos: darwin, goarch: "386" }
      - { goos: darwin, goarch: ppc64le }
    binary: "{{ .ProjectName }}_{{ .Os }}_{{ .Arch }}"
    no_unique_dist_dir: true
archives:
  - formats: [binary]
    name_template: "{{ .ProjectName }}_{{ .Os }}_{{ .Arch }}"
checksum:
  name_template: "checksums.txt"
  algorithm: sha256
snapshot:
  version_template: "{{ incpatch .Version }}-next"
changelog:
  sort: asc
  filters:
    exclude: ["^docs:", "^test:"]
GOREL

# Substitute tokens into the verbatim Go/release files.
sed -i.bak \
  -e "s|@@BINARY@@|${BINARY}|g" \
  -e "s|@@PREFIX@@|${PREFIX}|g" \
  "$TARGET/main.go" "$TARGET/main_test.go" "$TARGET/.goreleaser.yml"
rm -f "$TARGET"/main.go.bak "$TARGET"/main_test.go.bak "$TARGET"/.goreleaser.yml.bak
fi

# ---------------------------------------------------------------- harness + CI
if [[ "$STYLE" == "go" ]]; then
cat > "$TARGET/docker-compose.yml" <<YML
services:
  go-test:
    image: golang:1.21
    working_dir: /plugin
    command: ["go", "test", "./..."]
    volumes:
      - ".:/plugin"
  tests:
    image: buildkite/plugin-tester:latest
    volumes:
      - ".:/plugin:ro"
  lint:
    image: buildkite/plugin-linter:latest
    command: ["--id", "your-org/${NAME}"]
    volumes:
      - ".:/plugin:ro"
YML

cat > "$TARGET/.buildkite/pipeline.yml" <<YML
steps:
  - label: ":golang: test"
    command: go test ./...
    plugins:
      - docker#v5.11.0:
          image: "golang:1.21"
          mount-checkout: true
  - label: ":bash: shellcheck"
    plugins:
      - shellcheck#v1.3.0:
          files: hooks/**
  - label: ":sparkles: lint"
    plugins:
      - plugin-linter#v3.3.0:
          id: your-org/${NAME}
  - label: ":bats: hook tests"
    command: bats tests/
    plugins:
      - docker#v5.11.0:
          image: "buildkite/plugin-tester:latest"
          mount-checkout: true
YML
else
cat > "$TARGET/docker-compose.yml" <<YML
services:
  tests:
    image: buildkite/plugin-tester:latest
    volumes:
      - ".:/plugin:ro"
  lint:
    image: buildkite/plugin-linter:latest
    command: ["--id", "your-org/${NAME}"]
    volumes:
      - ".:/plugin:ro"
YML

cat > "$TARGET/.buildkite/pipeline.yml" <<YML
steps:
  - label: ":bash: shellcheck"
    plugins:
      - shellcheck#v1.3.0:
          files: hooks/**
  - label: ":sparkles: lint"
    plugins:
      - plugin-linter#v3.3.0:
          id: your-org/${NAME}
  - label: ":bats: tests"
    command: bats tests/
    plugins:
      - docker#v5.11.0:
          image: "buildkite/plugin-tester:latest"
          mount-checkout: true
YML
fi

cat > "$TARGET/.gitignore" <<'GI'
*.log
.DS_Store
GI

cat > "$TARGET/README.md" <<MD
# ${TITLE} Buildkite Plugin

TODO: describe the plugin.

## Example

\`\`\`yaml
steps:
  - command: "echo hello"
    plugins:
      - your-org/${NAME}#v1.0.0:
          # settings here
\`\`\`

## Configuration

See \`plugin.yml\` for the full schema.

## Testing

\`\`\`bash
docker-compose run --rm tests
docker-compose run --rm lint
\`\`\`
MD

# MIT license stub (year intentionally generic; update as needed).
cat > "$TARGET/LICENSE" <<'LICENSE_EOF'
MIT License

Copyright (c) the authors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
LICENSE_EOF

if command -v git >/dev/null 2>&1; then
  git -C "$TARGET" init -q && echo "    initialized git repo"
fi

echo "--- :white_check_mark: Scaffolded $TARGET"
echo "Next:"
echo "  cd $TARGET"
echo "  # edit plugin.yml + hooks/command, then:"
echo "  docker-compose run --rm tests"
