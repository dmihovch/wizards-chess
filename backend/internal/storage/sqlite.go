package storage

import (
	"context"
	"crypto/rand"
	"database/sql"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"strings"

	_ "modernc.org/sqlite"
)

//go:embed schema.sql
var schema string

type SQLite struct {
	DB *sql.DB
}

func Open(filename string, mode string) (*SQLite, error) {
	location := url.URL{Scheme: "file", Opaque: (&url.URL{Path: filename}).EscapedPath()}
	options := location.Query()
	options.Add("_pragma", "foreign_keys(1)")
	options.Add("_pragma", "busy_timeout(5000)")
	options.Add("_pragma", "journal_mode(WAL)")
	location.RawQuery = options.Encode()

	database, err := sql.Open("sqlite", location.String())
	if err != nil {
		return nil, err
	}
	database.SetMaxOpenConns(1)
	if _, err := database.Exec(schema); err != nil {
		database.Close()
		return nil, fmt.Errorf("initialize SQLite: %w", err)
	}
	if err := checkDatabaseMode(database, mode); err != nil {
		database.Close()
		return nil, err
	}
	return &SQLite{DB: database}, nil
}

func checkDatabaseMode(database *sql.DB, mode string) error {
	if _, err := database.Exec("INSERT INTO database_mode VALUES (1, ?) ON CONFLICT(singleton) DO NOTHING", mode); err != nil {
		return fmt.Errorf("initialize database mode: %w", err)
	}
	var storedMode string
	if err := database.QueryRow("SELECT mode FROM database_mode WHERE singleton = 1").Scan(&storedMode); err != nil {
		return fmt.Errorf("read database mode: %w", err)
	}
	if storedMode != mode {
		return fmt.Errorf("database is marked %s and cannot open in %s mode", storedMode, mode)
	}
	return nil
}

func (store *SQLite) EnsureDevelopmentUser(ctx context.Context, username string) error {
	// Existing databases require the legacy password column when adding a user.
	_, err := store.DB.ExecContext(ctx,
		"INSERT INTO users (username, password_hash) VALUES (?, X'') ON CONFLICT(username) DO NOTHING", username)
	return err
}

func (store *SQLite) ExternalUser(ctx context.Context, provider string, subject string, handle string) (string, error) {
	transaction, err := store.DB.BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer transaction.Rollback()

	var username string
	err = transaction.QueryRowContext(ctx,
		"SELECT username FROM auth_identities WHERE provider = ? AND subject = ?", provider, subject).Scan(&username)
	if err == nil {
		return username, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return "", err
	}

	username = handle
	result, err := transaction.ExecContext(ctx,
		"INSERT INTO users (username, password_hash) VALUES (?, X'') ON CONFLICT(username) DO NOTHING", username)
	if err := requireChange(result, err); errors.Is(err, ErrConflict) {
		username = handle[:min(len(handle), 13)] + "_" + strings.ToLower(rand.Text()[:10])
		_, err = transaction.ExecContext(ctx, "INSERT INTO users (username, password_hash) VALUES (?, X'')", username)
		if err != nil {
			return "", err
		}
	} else if err != nil {
		return "", err
	}
	if _, err := transaction.ExecContext(ctx, "INSERT INTO auth_identities VALUES (?, ?, ?)", provider, subject, username); err != nil {
		return "", err
	}
	return username, transaction.Commit()
}

func (store *SQLite) CreateMatch(ctx context.Context, username string) (MatchSummary, error) {
	match := MatchSummary{ID: rand.Text(), White: username}
	_, err := store.DB.ExecContext(ctx, "INSERT INTO matches (id, white) VALUES (?, ?)", match.ID, match.White)
	return match, err
}

func (store *SQLite) ListMatches(ctx context.Context, username string) ([]MatchSummary, error) {
	rows, err := store.DB.QueryContext(ctx, `
		SELECT id, white, COALESCE(black, '') FROM matches
		WHERE white = ? OR black = ?
		ORDER BY created_at DESC, id DESC LIMIT 50`, username, username)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	matches := []MatchSummary{}
	for rows.Next() {
		var match MatchSummary
		if err := rows.Scan(&match.ID, &match.White, &match.Black); err != nil {
			return nil, err
		}
		matches = append(matches, match)
	}
	return matches, rows.Err()
}

func (store *SQLite) ReadMatch(ctx context.Context, matchID string) (Match, error) {
	var match Match
	var moves string
	err := store.DB.QueryRowContext(ctx, `
		SELECT id, white, COALESCE(black, ''), revision, moves, draw_claim
		FROM matches WHERE id = ?`, matchID).
		Scan(&match.ID, &match.White, &match.Black, &match.Revision, &moves, &match.DrawClaim)
	if errors.Is(err, sql.ErrNoRows) {
		return Match{}, ErrNotFound
	}
	if err != nil {
		return Match{}, err
	}
	err = json.Unmarshal([]byte(moves), &match.Moves)
	return match, err
}

func (store *SQLite) JoinMatch(ctx context.Context, matchID string, username string) error {
	result, err := store.DB.ExecContext(ctx, `
		UPDATE matches SET black = ?, revision = revision + 1
		WHERE id = ? AND black IS NULL AND white <> ?`, username, matchID, username)
	return requireChange(result, err)
}

func (store *SQLite) SaveMatch(ctx context.Context, match Match) error {
	moves, err := json.Marshal(match.Moves)
	if err != nil {
		return err
	}
	result, err := store.DB.ExecContext(ctx, `
		UPDATE matches SET moves = ?, draw_claim = ?, revision = revision + 1
		WHERE id = ? AND revision = ?`, string(moves), match.DrawClaim, match.ID, match.Revision)
	return requireChange(result, err)
}

func requireChange(result sql.Result, err error) error {
	if err != nil {
		return err
	}
	count, err := result.RowsAffected()
	if err == nil && count == 0 {
		return ErrConflict
	}
	return err
}
