package appdb

import (
	"context"
	"database/sql"
	"errors"
	"time"
)

// ErrNotFound is returned when a requested row does not exist.
var ErrNotFound = errors.New("appdb: not found")

// CreateUser inserts a new user and returns it with its assigned ID.
func (s *Store) CreateUser(ctx context.Context, u User) (*User, error) {
	if u.CreatedAt.IsZero() {
		u.CreatedAt = time.Now().UTC()
	}
	if u.Source == "" {
		u.Source = SourceLocal
	}
	// Language is deliberately left empty unless the caller sets one: empty means
	// "never chosen", which lets the UI follow the browser's language instead of
	// pinning every new account to English.
	if u.PageSize == 0 {
		u.PageSize = DefaultPageSize
	}
	res, err := s.db.ExecContext(ctx, `INSERT INTO users
		(username, password_hash, is_admin, source, can_download, can_upload, can_edit, language, page_size, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		u.Username, u.PasswordHash, b2i(u.IsAdmin), string(u.Source),
		b2i(u.CanDownload), b2i(u.CanUpload), b2i(u.CanEdit), u.Language, u.PageSize, u.CreatedAt.Format(timeLayout))
	if err != nil {
		return nil, err
	}
	u.ID, _ = res.LastInsertId()
	return &u, nil
}

const userCols = `id, username, password_hash, is_admin, source, can_download, can_upload, can_edit, language, page_size, sort, sort_order, group_series, show_recommended, show_history, (kindle_cred IS NOT NULL), kindle_device, kindle_account, created_at`

func scanUser(sc interface{ Scan(...any) error }) (*User, error) {
	var u User
	var src, lang, sortField, sortOrder, created string
	var admin, dl, up, ed, groupSeries, showRec, showHist, kindleLinked int
	if err := sc.Scan(&u.ID, &u.Username, &u.PasswordHash, &admin, &src, &dl, &up, &ed, &lang, &u.PageSize, &sortField, &sortOrder, &groupSeries, &showRec, &showHist, &kindleLinked, &u.KindleDevice, &u.KindleAccount, &created); err != nil {
		return nil, err
	}
	u.KindleLinked = kindleLinked != 0
	u.IsAdmin = admin != 0
	u.CanDownload = dl != 0
	u.CanUpload = up != 0
	u.CanEdit = ed != 0
	u.Source = UserSource(src)
	u.Language = lang
	u.Sort = sortField
	u.SortOrder = sortOrder
	u.GroupSeries = groupSeries != 0
	u.ShowRecommended = showRec != 0
	u.ShowHistory = showHist != 0
	u.CreatedAt, _ = time.Parse(timeLayout, created)
	return &u, nil
}

// SetUserLanguage updates a user's UI language preference.
func (s *Store) SetUserLanguage(ctx context.Context, id int64, language string) error {
	_, err := s.db.ExecContext(ctx, "UPDATE users SET language=? WHERE id=?", language, id)
	return err
}

// Page-size bounds for the per-account library preference.
const (
	DefaultPageSize = 36
	MinPageSize     = 12
	MaxPageSize     = 200
)

// SetUserPageSize updates a user's library page-size preference.
func (s *Store) SetUserPageSize(ctx context.Context, id int64, pageSize int) error {
	_, err := s.db.ExecContext(ctx, "UPDATE users SET page_size=? WHERE id=?", pageSize, id)
	return err
}

// SetUserSort updates a user's library sort field.
func (s *Store) SetUserSort(ctx context.Context, id int64, sort string) error {
	_, err := s.db.ExecContext(ctx, "UPDATE users SET sort=? WHERE id=?", sort, id)
	return err
}

// SetUserSortOrder updates a user's library sort direction ("asc" | "desc").
func (s *Store) SetUserSortOrder(ctx context.Context, id int64, order string) error {
	_, err := s.db.ExecContext(ctx, "UPDATE users SET sort_order=? WHERE id=?", order, id)
	return err
}

// SetUserGroupSeries updates whether a user's library groups volumes into series.
func (s *Store) SetUserGroupSeries(ctx context.Context, id int64, on bool) error {
	v := 0
	if on {
		v = 1
	}
	_, err := s.db.ExecContext(ctx, "UPDATE users SET group_series=? WHERE id=?", v, id)
	return err
}

// SetUserShowRecommended toggles the home "Recommended for you" shelf for a user.
func (s *Store) SetUserShowRecommended(ctx context.Context, id int64, on bool) error {
	v := 0
	if on {
		v = 1
	}
	_, err := s.db.ExecContext(ctx, "UPDATE users SET show_recommended=? WHERE id=?", v, id)
	return err
}

// SetUserShowHistory toggles the home "Continue reading" shelf for a user.
func (s *Store) SetUserShowHistory(ctx context.Context, id int64, on bool) error {
	v := 0
	if on {
		v = 1
	}
	_, err := s.db.ExecContext(ctx, "UPDATE users SET show_history=? WHERE id=?", v, id)
	return err
}

// GetUserByUsername looks up a user by (case-insensitive) username.
func (s *Store) GetUserByUsername(ctx context.Context, username string) (*User, error) {
	row := s.db.QueryRowContext(ctx, "SELECT "+userCols+" FROM users WHERE username=?", username)
	u, err := scanUser(row)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	return u, err
}

// GetUser looks up a user by ID.
func (s *Store) GetUser(ctx context.Context, id int64) (*User, error) {
	row := s.db.QueryRowContext(ctx, "SELECT "+userCols+" FROM users WHERE id=?", id)
	u, err := scanUser(row)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, ErrNotFound
	}
	return u, err
}

// ListUsers returns all users ordered by username.
func (s *Store) ListUsers(ctx context.Context) ([]User, error) {
	rows, err := s.db.QueryContext(ctx, "SELECT "+userCols+" FROM users ORDER BY username")
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []User
	for rows.Next() {
		u, err := scanUser(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, *u)
	}
	return out, rows.Err()
}

// CountUsers returns the number of users (used to decide first-run admin setup).
func (s *Store) CountUsers(ctx context.Context) (int, error) {
	var n int
	err := s.db.QueryRowContext(ctx, "SELECT COUNT(*) FROM users").Scan(&n)
	return n, err
}

// UpdateUser persists mutable fields (permissions, admin, password hash).
func (s *Store) UpdateUser(ctx context.Context, u *User) error {
	_, err := s.db.ExecContext(ctx, `UPDATE users SET
		password_hash=?, is_admin=?, can_download=?, can_upload=?, can_edit=? WHERE id=?`,
		u.PasswordHash, b2i(u.IsAdmin), b2i(u.CanDownload), b2i(u.CanUpload), b2i(u.CanEdit), u.ID)
	return err
}

// DeleteUser removes a user and their sessions/shelves.
func (s *Store) DeleteUser(ctx context.Context, id int64) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	for _, q := range []string{
		"DELETE FROM sessions WHERE user_id=?",
		"DELETE FROM shelf_books WHERE shelf_id IN (SELECT id FROM shelves WHERE user_id=?)",
		"DELETE FROM shelves WHERE user_id=?",
		"DELETE FROM read_progress WHERE user_id=?",
		"DELETE FROM users WHERE id=?",
	} {
		if _, err := tx.ExecContext(ctx, q, id); err != nil {
			tx.Rollback()
			return err
		}
	}
	return tx.Commit()
}

func b2i(b bool) int {
	if b {
		return 1
	}
	return 0
}
