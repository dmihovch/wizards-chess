PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

BEGIN;

CREATE TABLE IF NOT EXISTS users (
    username TEXT PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY,
    username TEXT NOT NULL REFERENCES users(username),
    expires INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS matches (
    id TEXT PRIMARY KEY,
    white TEXT NOT NULL REFERENCES users(username),
    black TEXT REFERENCES users(username),
    revision INTEGER NOT NULL DEFAULT 1,
    moves TEXT NOT NULL DEFAULT '[]',
    draw TEXT NOT NULL DEFAULT '',
    CHECK (black IS NULL OR white <> black)
);

PRAGMA application_id = 1465533256;
COMMIT;
