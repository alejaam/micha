package main

import (
	"net"
	"net/http"
	"testing"
	"time"

	"micha/backend/internal/infrastructure/config"
)

func TestNewHTTPServerAppliesTimeouts(t *testing.T) {
	s := newHTTPServer(config.Config{HTTPPort: "1", ReadHeaderTimeout: time.Second, ReadTimeout: 2 * time.Second, WriteTimeout: 3 * time.Second, IdleTimeout: 4 * time.Second}, http.NewServeMux())
	if s.ReadHeaderTimeout != time.Second || s.ReadTimeout != 2*time.Second || s.WriteTimeout != 3*time.Second || s.IdleTimeout != 4*time.Second {
		t.Fatalf("timeouts not applied: %+v", s)
	}
}

// A client that never finishes its headers must be disconnected.
func TestSlowClientIsDisconnected(t *testing.T) {
	s := newHTTPServer(config.Config{ReadHeaderTimeout: 100 * time.Millisecond, ReadTimeout: time.Second, WriteTimeout: time.Second, IdleTimeout: time.Second}, http.NewServeMux())
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	go func() { _ = s.Serve(ln) }()
	defer s.Close()

	conn, err := net.Dial("tcp", ln.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	_, _ = conn.Write([]byte("GET / HTTP/1.1\r\nHost: x\r\n")) // headers never terminated
	_ = conn.SetReadDeadline(time.Now().Add(2 * time.Second))
	buf := make([]byte, 256)
	for {
		if _, err = conn.Read(buf); err != nil {
			break
		}
	}
	if ne, ok := err.(net.Error); ok && ne.Timeout() {
		t.Fatal("server did not close slow connection")
	}
}
