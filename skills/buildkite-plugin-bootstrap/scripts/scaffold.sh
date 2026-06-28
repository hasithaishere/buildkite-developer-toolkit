#!/usr/bin/env bash
# Scaffold a new Buildkite plugin repository.
# Usage: scaffold.sh <plugin-name> <bash|docker> [target-dir]
set -euo pipefail

NAME="${1:-}"
STYLE="${2:-bash}"
TARGET="${3:-}"

if [[ -z "$NAME" ]]; then
  echo "usage: scaffold.sh <plugin-name> <bash|docker> [target-dir]" >&2
  exit 1
fi
if [[ "$STYLE" != "bash" && "$STYLE" != "docker" ]]; then
  echo "error: style must be 'bash' or 'docker' (got '$STYLE')" >&2
  exit 1
fi

# Strip a trailing -buildkite-plugin if the user included it.
NAME="${NAME%-buildkite-plugin}"
[[ -z "$TARGET" ]] && TARGET="${NAME}-buildkite-plugin"

# Env-var prefix: uppercase, every non-alphanumeric -> underscore.
PREFIX="BUILDKITE_PLUGIN_$(printf '%s' "$NAME" | tr '[:lower:]' '[:upper:]' | sed 's/[^A-Z0-9]/_/g')"
# Human title: "slack-notify" -> "Slack Notify"
TITLE="$(printf '%s' "$NAME" | tr -- '-_' '  ' | awk '{for(i=1;i<=NF;i++){$i=toupper(substr($i,1,1)) substr($i,2)}}1')"

if [[ -e "$TARGET" ]]; then
  echo "error: target '$TARGET' already exists" >&2
  exit 1
fi

echo "--- Scaffolding $STYLE plugin '$NAME' into $TARGET"
echo "    env-var prefix: ${PREFIX}_*"
mkdir -p "$TARGET"/{hooks,tests,.buildkite}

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
else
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
fi

# ---------------------------------------------------------------- hooks/command
if [[ "$STYLE" == "bash" ]]; then
cat > "$TARGET/hooks/command" <<HOOK
#!/bin/bash
set -euo pipefail

message="\${${PREFIX}_MESSAGE:-}"
if [[ -z "\$message" ]]; then
  echo "+++ :boom: ${NAME} plugin: 'message' is required" >&2
  exit 1
fi

echo "\$message"
HOOK
else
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
else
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
fi

# ---------------------------------------------------------------- harness + CI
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
