package config

import (
	"testing"
	"time"
)

func setReq(t *testing.T) {
	t.Setenv("DATABASE_URL", "x")
	t.Setenv("JWT_SECRET", "y")
}

func TestLoadTimeoutDefaults(t *testing.T) {
	setReq(t)
	c, err := Load()
	if err != nil {
		t.Fatal(err)
	}
	if c.ReadHeaderTimeout != 5*time.Second || c.ReadTimeout != 15*time.Second || c.WriteTimeout != 30*time.Second || c.IdleTimeout != 60*time.Second {
		t.Fatalf("unexpected defaults: %+v", c)
	}
}

func TestLoadTimeoutOverrideAndInvalid(t *testing.T) {
	setReq(t)
	t.Setenv("HTTP_READ_TIMEOUT", "2s")
	c, err := Load()
	if err != nil || c.ReadTimeout != 2*time.Second {
		t.Fatalf("override failed: %v %v", c.ReadTimeout, err)
	}
	for _, bad := range []string{"abc", "0s", "-1s"} {
		t.Setenv("HTTP_WRITE_TIMEOUT", bad)
		if _, err = Load(); err == nil {
			t.Fatalf("expected error for %q", bad)
		}
	}
}
