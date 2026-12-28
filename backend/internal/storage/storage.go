package storage

import "errors"

var (
	ErrNotFound = errors.New("record not found")
	ErrConflict = errors.New("record changed")
)

type MatchSummary struct {
	ID    string `json:"id"`
	White string `json:"white"`
	Black string `json:"black"`
}

type Match struct {
	MatchSummary
	Revision  int
	Moves     []string
	DrawClaim string
}
