package main

import (
	"context"
	"errors"
	"log"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"syscall"
	"time"

	"github.com/alexedwards/scs/sqlite3store"
	"github.com/alexedwards/scs/v2"
	"github.com/dmihovch/wizards-chess/backend/internal/httpapi"
	"github.com/dmihovch/wizards-chess/backend/internal/storage"
)

const (
	localAddress        = "127.0.0.1:8080"
	developmentDatabase = "../var/wizards-chess.sqlite"
	readTimeout         = 5 * time.Second
	writeTimeout        = 10 * time.Second
	idleTimeout         = 30 * time.Second
	shutdownTimeout     = 10 * time.Second
	sessionLifetime     = 14 * 24 * time.Hour
)

func main() {
	if err := run(); err != nil {
		log.Fatal(err)
	}
}

func run() error {
	listen := setting("WIZARDS_CHESS_LISTEN", localAddress)
	filename, development, err := databaseSettings(listen)
	if err != nil {
		return err
	}
	webDirectory := setting("WIZARDS_CHESS_WEB", "../frontend/dist")
	secureCookies, err := strconv.ParseBool(setting("WIZARDS_CHESS_SECURE_COOKIES", "false"))
	if err != nil {
		return err
	}
	providers, err := configuredProviders(development, secureCookies)
	if err != nil {
		return err
	}
	mode := "production"
	if development {
		mode = "development"
	}
	if err := os.MkdirAll(filepath.Dir(filename), 0700); err != nil {
		return err
	}
	store, err := storage.Open(filename, mode)
	if err != nil {
		return err
	}
	defer store.DB.Close()

	sessionStore := sqlite3store.New(store.DB)
	defer sessionStore.StopCleanup()
	sessions := scs.New()
	sessions.Store = sessionStore
	sessions.Lifetime = sessionLifetime
	sessions.Cookie.Name = "wizards_chess_" + mode + "_session"
	sessions.Cookie.Secure = secureCookies
	sessions.Cookie.HttpOnly = true
	sessions.Cookie.SameSite = http.SameSiteLaxMode

	mux := http.NewServeMux()
	mux.Handle("/api/", httpapi.NewHandler(store, sessions, providers, development))
	mux.HandleFunc("GET /healthz", func(writer http.ResponseWriter, request *http.Request) {
		if err := store.DB.PingContext(request.Context()); err != nil {
			http.Error(writer, "database unavailable", http.StatusServiceUnavailable)
			return
		}
		writer.WriteHeader(http.StatusNoContent)
	})
	site := http.NewServeMux()
	site.Handle("GET /", http.FileServer(http.Dir(webDirectory)))
	mux.Handle("/", site)
	if _, err := os.Stat(filepath.Join(webDirectory, "index.html")); err != nil {
		if secureCookies {
			return err
		}
		log.Printf("Web build missing from %s. Start Vite for development.", webDirectory)
	}

	server := &http.Server{
		Addr: listen,
		Handler: http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
			writer.Header().Set("Referrer-Policy", "no-referrer")
			writer.Header().Set("X-Content-Type-Options", "nosniff")
			mux.ServeHTTP(writer, request)
		}),
		ReadTimeout:  readTimeout,
		WriteTimeout: writeTimeout,
		IdleTimeout:  idleTimeout,
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	result := make(chan error, 1)
	go func() {
		log.Printf("Wizards Chess listening on %s with a %s database", server.Addr, mode)
		result <- server.ListenAndServe()
	}()
	select {
	case err := <-result:
		return err
	case <-ctx.Done():
		deadline, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
		defer cancel()
		err := server.Shutdown(deadline)
		return err
	}
}

func databaseSettings(listen string) (string, bool, error) {
	if production := os.Getenv("WIZARDS_CHESS_DATABASE"); production != "" {
		if os.Getenv("WIZARDS_CHESS_DEV_DATABASE") != "" {
			return "", false, errors.New("set only one of WIZARDS_CHESS_DATABASE and WIZARDS_CHESS_DEV_DATABASE")
		}
		return production, false, nil
	}

	host, _, err := net.SplitHostPort(listen)
	address, parseErr := netip.ParseAddr(host)
	if err != nil || parseErr != nil || !address.IsLoopback() {
		return "", false, errors.New("the development database requires a loopback IP in WIZARDS_CHESS_LISTEN")
	}
	return setting("WIZARDS_CHESS_DEV_DATABASE", developmentDatabase), true, nil
}

func setting(name string, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}
