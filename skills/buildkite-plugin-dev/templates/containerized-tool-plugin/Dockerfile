# Minimal image packaging the plugin's tool.
# Build & publish on a tag so the wrapper hook can pull a pinned version:
#   docker build -t your-org/example-report-buildkite-plugin:v0.1.0 .
#   docker push  your-org/example-report-buildkite-plugin:v0.1.0
FROM alpine:3.20

RUN apk add --no-cache bash

# The tool calls buildkite-agent to post annotations. Provide it WITHOUT a
# `curl | bash` install (a supply-chain risk): either COPY a pinned, checksum-
# verified binary in here, or have bin/run call the Buildkite Agent REST API
# directly using BUILDKITE_AGENT_ACCESS_TOKEN + BUILDKITE_AGENT_ENDPOINT.
#   COPY --from=buildkite/agent:3 /usr/local/bin/buildkite-agent /usr/local/bin/

COPY bin/run /usr/local/bin/run
RUN chmod +x /usr/local/bin/run

# Drop root.
RUN adduser -D -u 10001 plugin
USER plugin

ENTRYPOINT ["/usr/local/bin/run"]
