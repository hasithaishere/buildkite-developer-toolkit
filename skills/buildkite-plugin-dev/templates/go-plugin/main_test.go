package main

import "testing"

// fakeEnv builds a getenv function from a map for hermetic tests.
func fakeEnv(m map[string]string) func(string) string {
	return func(k string) string { return m[k] }
}

func TestLoadConfigRequiresMessage(t *testing.T) {
	if _, err := loadConfig(fakeEnv(nil)); err == nil {
		t.Fatal("expected error when message is missing")
	}
}

func TestLoadConfigReadsScalars(t *testing.T) {
	c, err := loadConfig(fakeEnv(map[string]string{
		envPrefix + "MESSAGE":   "hello",
		envPrefix + "UPPERCASE": "true",
	}))
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if c.Message != "hello" || !c.Uppercase {
		t.Fatalf("unexpected config: %+v", c)
	}
}

func TestRenderUppercase(t *testing.T) {
	got := render(config{Message: "hi there", Uppercase: true})
	if got != "HI THERE" {
		t.Fatalf("got %q, want %q", got, "HI THERE")
	}
}

func TestRenderPlain(t *testing.T) {
	if got := render(config{Message: "Hi"}); got != "Hi" {
		t.Fatalf("got %q, want %q", got, "Hi")
	}
}
