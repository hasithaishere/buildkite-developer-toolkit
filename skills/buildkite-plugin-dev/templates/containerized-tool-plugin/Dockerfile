# Minimal image packaging the plugin's tool.
# Build & publish on a tag so the wrapper hook can pull a pinned version:
#   docker build -t your-org/example-report-buildkite-plugin:v0.1.0 .
#   docker push  your-org/example-report-buildkite-plugin:v0.1.0
FROM alpine:3.20

# The tool calls buildkite-agent to post annotations, so it must be in the image.
# (Alternatively, call the Buildkite Agent REST API directly using
# BUILDKITE_AGENT_ACCESS_TOKEN + BUILDKITE_AGENT_ENDPOINT.)
RUN apk add --no-cache bash curl \
  && curl -fsSL https://raw.githubusercontent.com/buildkite/agent/main/install.sh | bash || true

COPY bin/run /usr/local/bin/run
RUN chmod +x /usr/local/bin/run

ENTRYPOINT ["/usr/local/bin/run"]
