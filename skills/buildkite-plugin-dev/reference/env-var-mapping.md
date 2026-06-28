# YAML config → environment variable mapping

When a pipeline uses your plugin, the Buildkite agent converts the YAML you
receive under `plugins:` into environment variables that your hooks read. This
is the single most error-prone part of plugin development — get the names right.

## The algorithm

For a plugin referenced as `my-org/my-plugin#v1.0.0`, each setting becomes:

```
BUILDKITE_PLUGIN_<PLUGIN_NAME>_<SETTING_PATH>
```

Rules applied to both the plugin name and the setting keys:

1. Everything is **UPPERCASED**.
2. Every character that is **not** `A–Z` or `0–9` is replaced with `_`
   (hyphens, dots, spaces → `_`).
3. **Nested objects** are flattened by joining keys with `_`.
4. **Arrays/lists** append a zero-based index: `_0`, `_1`, `_2`, ...

The plugin name used is the repo name **without** the `-buildkite-plugin`
suffix. So `my-org/docker-buildkite-plugin` → `DOCKER`.

## Examples

### Scalars
```yaml
steps:
  - command: "echo hi"
    plugins:
      - my-org/my-plugin#v1.0.0:
          message: "hello world"
          timeout: 30
          dry-run: true
```
becomes:
```
BUILDKITE_PLUGIN_MY_PLUGIN_MESSAGE="hello world"
BUILDKITE_PLUGIN_MY_PLUGIN_TIMEOUT="30"
BUILDKITE_PLUGIN_MY_PLUGIN_DRY_RUN="true"
```
Note `dry-run` → `DRY_RUN` (hyphen became underscore). Read it as:
```bash
DRY_RUN="${BUILDKITE_PLUGIN_MY_PLUGIN_DRY_RUN:-false}"
```

### Nested objects
```yaml
plugins:
  - my-org/my-plugin#v1.0.0:
      build:
        context: "."
        target: "prod"
```
becomes:
```
BUILDKITE_PLUGIN_MY_PLUGIN_BUILD_CONTEXT="."
BUILDKITE_PLUGIN_MY_PLUGIN_BUILD_TARGET="prod"
```

### Arrays
```yaml
plugins:
  - my-org/my-plugin#v1.0.0:
      environment:
        - "FOO=1"
        - "BAR=2"
      volumes:
        - "/a:/a"
        - "/b:/b"
```
becomes:
```
BUILDKITE_PLUGIN_MY_PLUGIN_ENVIRONMENT_0="FOO=1"
BUILDKITE_PLUGIN_MY_PLUGIN_ENVIRONMENT_1="BAR=2"
BUILDKITE_PLUGIN_MY_PLUGIN_VOLUMES_0="/a:/a"
BUILDKITE_PLUGIN_MY_PLUGIN_VOLUMES_1="/b:/b"
```

## Reading an array safely in Bash

There is no native "array env var", so iterate by index until a var is unset:

```bash
read_list() {
  # usage: read_list BUILDKITE_PLUGIN_MY_PLUGIN_VOLUMES
  local prefix="$1" i=0 var val
  while true; do
    var="${prefix}_${i}"
    val="${!var:-}"
    if [[ -z "${!var+x}" ]]; then break; fi   # stop when the var is UNSET
    printf '%s\n' "$val"
    i=$((i + 1))
  done
}

while IFS= read -r volume; do
  args+=( --volume "$volume" )
done < <(read_list "BUILDKITE_PLUGIN_MY_PLUGIN_VOLUMES")
```

The `${!var+x}` test distinguishes "unset" (stop) from "empty string" (keep).

## Multiple instances of the same plugin

If the same plugin appears more than once on a step, Buildkite suffixes later
instances. Handle the common single-instance case first; only special-case
repeated instances if your plugin documents that it supports them.

## Quick checklist
- [ ] Did you uppercase and replace non-alphanumerics with `_`?
- [ ] Did you strip `-buildkite-plugin` from the repo name?
- [ ] Arrays read by index with an unset-check, not a fixed count?
- [ ] Every read has a `:-default` (or explicit "required" validation)?
