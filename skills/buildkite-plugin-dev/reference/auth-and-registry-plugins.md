# Authentication / registry-login plugins

Some plugins exist purely to **authenticate** before the build — log in to a
container registry, assume a cloud role. The canonical examples are
`docker-login` (any registry) and `ecr` (Amazon ECR). This shape has its own
hook choices and strict secret-handling rules.

> References:
> - https://github.com/buildkite-plugins/docker-login-buildkite-plugin
> - https://github.com/buildkite-plugins/ecr-buildkite-plugin
>
> See also the `pipeline-security` skill for the pipeline-author's view of
> secrets/OIDC; this page is the plugin-author's view.

## Which hook?

Use the **`environment`** hook. It runs first and exports state for *every*
later hook in the job (including `command`), so a login done here is in effect
for the whole step. Pair it with **`pre-exit`** to log out / clean up — `pre-exit`
always runs, even on failure.

```
hooks/
├── environment   # authenticate (docker login / assume role)
└── pre-exit      # logout / remove temp credentials
```

## The cardinal rule: never expose the secret

1. **Read the secret from an env var named by config** (`password-env`,
   default e.g. `DOCKER_LOGIN_PASSWORD`) — the secret value never appears in
   pipeline YAML, only the *name* of the variable does.
2. **Pass it via `--password-stdin`**, never as a CLI argument (args are visible
   in `ps`/process listings).
3. **Never `echo`/`set -x`** around the secret.

```bash
#!/bin/bash
set -euo pipefail

username="$(plugin_read_config USERNAME)"
password_env="$(plugin_read_config PASSWORD_ENV DOCKER_LOGIN_PASSWORD)"
server="$(plugin_read_config SERVER "")"   # blank = Docker Hub

password="${!password_env:-}"   # indirect: read the var the user named
if [[ -z "$password" ]]; then
  echo "+++ :boom: docker-login: \$${password_env} is not set" >&2
  exit 1
fi

# --password-stdin keeps the secret off the command line and out of logs.
printf '%s' "$password" | docker login ${server:+"$server"} \
  --username "$username" --password-stdin
```

## Cleanup in `pre-exit`

```bash
#!/bin/bash
set -euo pipefail
is_true "$(plugin_read_config DISABLE_LOGOUT false)" && exit 0
server="$(plugin_read_config SERVER "")"
docker logout ${server:+"$server"} || true   # never fail the build on logout
```

## Extra hardening worth copying (docker-login)
- **Isolated config per job**: point `DOCKER_CONFIG` at a temp dir so creds don't
  persist into other jobs on the same agent; remove it in `pre-exit`.
- **Multiple registries**: accept `server` as a list and loop, logging into each.
- **Retries**: wrap the login in a small retry loop for transient registry/DNS
  failures (`retries` setting).

## Cloud registries: OIDC instead of static keys (ecr)

For Amazon ECR, prefer **OIDC federation** over stored AWS keys — mint a
Buildkite OIDC token, exchange it for short-lived role credentials, then get an
ECR password:

```bash
# 1) Buildkite OIDC token -> AWS creds (short-lived, no stored secret)
oidc="$(buildkite-agent oidc request-token --audience sts.amazonaws.com)"
creds="$(aws sts assume-role-with-web-identity \
  --role-arn "$role_arn" --role-session-name "bk-$BUILDKITE_BUILD_NUMBER" \
  --web-identity-token "$oidc" --query Credentials --output json)"
# export AWS_ACCESS_KEY_ID/SECRET/SESSION_TOKEN from $creds ...

# 2) ECR password -> docker login (still --password-stdin)
aws ecr get-login-password --region "$region" \
  | docker login --username AWS --password-stdin "${account_id}.dkr.ecr.${region}.amazonaws.com"
```

Notes:
- Default `region` from `AWS_DEFAULT_REGION` (fall back to a sane default);
  default `account-id` from the current identity if not configured.
- Support **multiple account-ids** for cross-account pulls, and the literal
  `public.ecr.aws` for ECR Public.
- Bind the IAM trust policy to specific OIDC claims (org/pipeline/branch) — see
  the `pipeline-security` skill.

## Checklist
- [ ] Authenticate in `environment`; clean up in `pre-exit` (always runs).
- [ ] Secret read by env-var indirection; **never** in YAML.
- [ ] `--password-stdin`; never a CLI arg; never echoed; no `set -x` near it.
- [ ] Isolated `DOCKER_CONFIG` per job; removed on exit.
- [ ] Cloud auth via OIDC + assume-role, not long-lived keys.
- [ ] Retry transient auth failures; `docker logout` never fails the build.
