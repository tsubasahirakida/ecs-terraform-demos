package main

import (
	"context"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

// ビルド時に -ldflags "-X main.gitSHA=..." で埋め込む。
var gitSHA = "unknown"

type response struct {
	GitSHA     string `json:"gitSha"`
	Hostname   string `json:"hostname"`
	HasMessage bool   `json:"hasMessage"`
}

func main() {
	hostname, _ := os.Hostname()
	// シークレットの値そのものは返さない。渡されたかどうかだけを返す。
	_, hasMessage := os.LookupEnv("APP_MESSAGE")
	failHealthcheck := os.Getenv("FAIL_HEALTHCHECK") == "true"

	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(response{
			GitSHA:     gitSHA,
			Hostname:   hostname,
			HasMessage: hasMessage,
		})
	})
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		if failHealthcheck {
			http.Error(w, "unhealthy", http.StatusInternalServerError)
			return
		}
		w.Write([]byte("ok\n"))
	})

	srv := &http.Server{
		Addr:              ":8080",
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
	}

	// ECS はタスクを止めるとき、まず SIGTERM を送る。
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stop()

	go func() {
		log.Printf("listening on %s (gitSha=%s)", srv.Addr, gitSHA)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("listen: %v", err)
		}
	}()

	<-ctx.Done()
	log.Print("shutting down")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Printf("shutdown: %v", err)
	}
	log.Print("stopped")
}
