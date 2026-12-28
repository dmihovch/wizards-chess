CREATE TABLE IF NOT EXISTS users (
    username TEXT PRIMARY KEY NOT NULL,
    password_hash BLOB NOT NULL
);

CREATE TABLE IF NOT EXISTS database_mode (
    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
    mode TEXT NOT NULL CHECK (mode IN ('development', 'production'))
);

CREATE TABLE IF NOT EXISTS auth_identities (
    provider TEXT NOT NULL,
    subject TEXT NOT NULL,
    username TEXT NOT NULL REFERENCES users(username),
    PRIMARY KEY (provider, subject)
);

CREATE TABLE IF NOT EXISTS matches (
    id TEXT PRIMARY KEY NOT NULL,
    white TEXT NOT NULL REFERENCES users(username),
    black TEXT REFERENCES users(username),
    revision INTEGER NOT NULL DEFAULT 1,
    moves TEXT NOT NULL DEFAULT '[]',
    draw_claim TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL DEFAULT (unixepoch()),
    CHECK (black IS NULL OR white <> black)
);

CREATE INDEX IF NOT EXISTS matches_white_created ON matches (white, created_at DESC);
CREATE INDEX IF NOT EXISTS matches_black_created ON matches (black, created_at DESC);

CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY NOT NULL,
    data BLOB NOT NULL,
    expiry REAL NOT NULL
);

CREATE INDEX IF NOT EXISTS sessions_expiry ON sessions (expiry);
