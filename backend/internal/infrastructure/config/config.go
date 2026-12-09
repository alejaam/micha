package config

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"
)

// Config holds all runtime configuration values.
type Config struct {
	HTTPPort           string
	DatabaseURL        string
	JWTSecret          string
	AllowedOrigins     []string
	AllowOwnerOnBehalf bool
	Environment        string
	// InviteDelivery selects the invite delivery adapter (INVITE_DELIVERY). Empty = not configured.
	InviteDelivery string
	// HTTP server timeouts (HTTP_READ_HEADER_TIMEOUT, HTTP_READ_TIMEOUT, HTTP_WRITE_TIMEOUT, HTTP_IDLE_TIMEOUT).
	ReadHeaderTimeout time.Duration
	ReadTimeout       time.Duration
	WriteTimeout      time.Duration
	IdleTimeout       time.Duration
}

// Load reads configuration from environment variables.
// Returns an error if required variables are missing.
func Load() (Config, error) {
	port := os.Getenv("HTTP_PORT")
	if port == "" {
		port = "8080"
	}

	env := os.Getenv("ENVIRONMENT")
	if env == "" {
		env = "development"
	}

	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		return Config{}, fmt.Errorf("DATABASE_URL environment variable is required")
	}

	jwtSecret := os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		return Config{}, fmt.Errorf("JWT_SECRET environment variable is required")
	}

	timeouts := [4]time.Duration{}
	for i, t := range []struct {
		name string
		def  time.Duration
	}{
		{"HTTP_READ_HEADER_TIMEOUT", 5 * time.Second},
		{"HTTP_READ_TIMEOUT", 15 * time.Second},
		{"HTTP_WRITE_TIMEOUT", 30 * time.Second},
		{"HTTP_IDLE_TIMEOUT", 60 * time.Second},
	} {
		d, parseErr := parseDuration(t.name, t.def)
		if parseErr != nil {
			return Config{}, parseErr
		}
		timeouts[i] = d
	}

	return Config{
		ReadHeaderTimeout:  timeouts[0],
		ReadTimeout:        timeouts[1],
		WriteTimeout:       timeouts[2],
		IdleTimeout:        timeouts[3],
		HTTPPort:           port,
		DatabaseURL:        dbURL,
		JWTSecret:          jwtSecret,
		AllowedOrigins:     parseAllowedOrigins(os.Getenv("ALLOWED_ORIGINS")),
		AllowOwnerOnBehalf: parseBoolDefaultTrue(os.Getenv("ALLOW_OWNER_ON_BEHALF")),
		Environment:        env,
		InviteDelivery:     os.Getenv("INVITE_DELIVERY"),
	}, nil
}

// parseAllowedOrigins splits a comma-separated list of origins.
// Returns ["*"] if the input is empty (allow all in development).
func parseAllowedOrigins(raw string) []string {
	if raw == "" {
		return []string{"*"}
	}
	origins := strings.Split(raw, ",")
	for i := range origins {
		origins[i] = strings.TrimSpace(origins[i])
	}
	return origins
}

func parseBoolDefaultTrue(raw string) bool {
	if strings.TrimSpace(raw) == "" {
		return true
	}
	v, err := strconv.ParseBool(strings.TrimSpace(raw))
	if err != nil {
		return true
	}
	return v
}

// parseDuration reads a positive Go duration (e.g. "15s") from env var name, or returns def if unset.
func parseDuration(name string, def time.Duration) (time.Duration, error) {
	raw := strings.TrimSpace(os.Getenv(name))
	if raw == "" {
		return def, nil
	}
	d, err := time.ParseDuration(raw)
	if err != nil || d <= 0 {
		return 0, fmt.Errorf("%s must be a positive duration like 15s, got %q", name, raw)
	}
	return d, nil
}
