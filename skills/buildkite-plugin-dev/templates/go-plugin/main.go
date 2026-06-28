// Command example-go-buildkite-plugin is the compiled core of a Buildkite
// plugin. The hooks/command shim downloads and execs this binary.
//
// It reads its configuration from the BUILDKITE_PLUGIN_EXAMPLE_GO_* environment
// variables the agent sets from the pipeline YAML, mirroring the conventions
// used by production plugins like monorepo-diff.
package main

import (
	"fmt"
	"os"
)

const envPrefix = "BUILDKITE_PLUGIN_EXAMPLE_GO_"

// config is the validated plugin configuration.
type config struct {
	Message   string
	Uppercase bool
	Env       []string
}

// loadConfig reads and validates config from the environment using getenv,
// which is injected so tests don't depend on the real process environment.
func loadConfig(getenv func(string) string) (config, error) {
	c := config{
		Message:   getenv(envPrefix + "MESSAGE"),
		Uppercase: getenv(envPrefix+"UPPERCASE") == "true",
		Env:       readList(getenv, envPrefix+"ENVIRONMENT"),
	}
	if c.Message == "" {
		return config{}, fmt.Errorf("'message' is required")
	}
	return c, nil
}

// readList reads an array setting stored as PREFIX_0, PREFIX_1, ... stopping at
// the first index whose variable is empty/unset.
func readList(getenv func(string) string, prefix string) []string {
	var out []string
	for i := 0; ; i++ {
		v := getenv(fmt.Sprintf("%s_%d", prefix, i))
		if v == "" {
			break
		}
		out = append(out, v)
	}
	return out
}

func render(c config) string {
	msg := c.Message
	if c.Uppercase {
		b := []byte(msg)
		for i := range b {
			if b[i] >= 'a' && b[i] <= 'z' {
				b[i] -= 'a' - 'A'
			}
		}
		msg = string(b)
	}
	return msg
}

func run(getenv func(string) string, stdout, stderr *os.File) int {
	c, err := loadConfig(getenv)
	if err != nil {
		fmt.Fprintf(stderr, "+++ :boom: example-go: %v\n", err)
		return 1
	}
	fmt.Fprintln(stdout, render(c))
	return 0
}

func main() {
	os.Exit(run(os.Getenv, os.Stdout, os.Stderr))
}
