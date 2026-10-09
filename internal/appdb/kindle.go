package appdb

import (
	"context"
	"database/sql"
	"time"
)

// Send to Kindle job states. A job is created pending, walks forward through
// converting → uploading, and ends in done or failed.
const (
	KindleJobPending    = "pending"
	KindleJobConverting = "converting"
	KindleJobUploading  = "uploading"
	KindleJobDone       = "done"
	KindleJobFailed     = "failed"
)

// KindleJob is one Send to Kindle delivery: convert a book, then hand it to
// Amazon. Progress is reported in converted pages, which is where essentially
// all of the wall-clock goes.
type KindleJob struct {
	ID         int64     `json:"id"`
	UserID     int64     `json:"-"`
	BookID     int64     `json:"bookId"`
	Title      string    `json:"title"`
	Status     string    `json:"status"`
	PagesDone  int       `json:"pagesDone"`
	PagesTotal int       `json:"pagesTotal"`
	Bytes      int64     `json:"bytes"`
	Error      string    `json:"error"`
	CreatedAt  time.Time `json:"createdAt"`
	UpdatedAt  time.Time `json:"updatedAt"`
}

// Done reports whether the job has reached a terminal state.
func (j *KindleJob) Done() bool { return j.Status == KindleJobDone || j.Status == KindleJobFailed }

// KindleCred returns the encrypted Amazon Device Credential for a user, or nil
// when the account has no Kindle linked. The bytes are opaque here: app.db
// stores the ciphertext and never holds the key.
func (s *Store) KindleCred(ctx context.Context, userID int64) ([]byte, error) {
	var cred []byte
	err := s.db.QueryRowContext(ctx, "SELECT kindle_cred FROM users WHERE id=?", userID).Scan(&cred)
	if err == sql.ErrNoRows {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return cred, nil
}

// SetKindleCred stores an encrypted device credential and the account name
// Amazon reported for it, clearing any previously chosen target device (the
// serials belong to the old registration).
func (s *Store) SetKindleCred(ctx context.Context, userID int64, cred []byte, accountName string) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE users SET kindle_cred=?, kindle_account=?, kindle_device='' WHERE id=?",
		cred, accountName, userID)
	return err
}

// ClearKindleCred unlinks a user's Kindle.
func (s *Store) ClearKindleCred(ctx context.Context, userID int64) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE users SET kindle_cred=NULL, kindle_account='', kindle_device='' WHERE id=?", userID)
	return err
}

// SetKindleDevice sets the delivery target's device serial ("" = every device
// registered to the account).
func (s *Store) SetKindleDevice(ctx context.Context, userID int64, serial string) error {
	_, err := s.db.ExecContext(ctx, "UPDATE users SET kindle_device=? WHERE id=?", serial, userID)
	return err
}

// CreateKindleJob inserts a pending job and returns it with its assigned ID.
func (s *Store) CreateKindleJob(ctx context.Context, userID, bookID int64, title string) (*KindleJob, error) {
	now := time.Now().UTC()
	res, err := s.db.ExecContext(ctx, `INSERT INTO kindle_jobs
		(user_id, book_id, title, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)`,
		userID, bookID, title, KindleJobPending, now.Format(timeLayout), now.Format(timeLayout))
	if err != nil {
		return nil, err
	}
	id, _ := res.LastInsertId()
	return &KindleJob{
		ID: id, UserID: userID, BookID: bookID, Title: title,
		Status: KindleJobPending, CreatedAt: now, UpdatedAt: now,
	}, nil
}

const kindleJobCols = `id, user_id, book_id, title, status, pages_done, pages_total, bytes, error, created_at, updated_at`

func scanKindleJob(sc interface{ Scan(...any) error }) (*KindleJob, error) {
	var j KindleJob
	var created, updated string
	if err := sc.Scan(&j.ID, &j.UserID, &j.BookID, &j.Title, &j.Status,
		&j.PagesDone, &j.PagesTotal, &j.Bytes, &j.Error, &created, &updated); err != nil {
		return nil, err
	}
	j.CreatedAt, _ = time.Parse(timeLayout, created)
	j.UpdatedAt, _ = time.Parse(timeLayout, updated)
	return &j, nil
}

// KindleJob returns one job. Callers must check UserID before serving it.
func (s *Store) KindleJob(ctx context.Context, id int64) (*KindleJob, error) {
	row := s.db.QueryRowContext(ctx, "SELECT "+kindleJobCols+" FROM kindle_jobs WHERE id=?", id)
	j, err := scanKindleJob(row)
	if err == sql.ErrNoRows {
		return nil, ErrNotFound
	}
	return j, err
}

// KindleJobs lists a user's most recent jobs, newest first.
func (s *Store) KindleJobs(ctx context.Context, userID int64, limit int) ([]KindleJob, error) {
	if limit <= 0 {
		limit = 20
	}
	rows, err := s.db.QueryContext(ctx,
		"SELECT "+kindleJobCols+" FROM kindle_jobs WHERE user_id=? ORDER BY id DESC LIMIT ?", userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []KindleJob
	for rows.Next() {
		j, err := scanKindleJob(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, *j)
	}
	return out, rows.Err()
}

// ActiveKindleJob returns a user's in-flight job for a book, if any, so a
// double-click does not queue the same delivery twice.
func (s *Store) ActiveKindleJob(ctx context.Context, userID, bookID int64) (*KindleJob, error) {
	row := s.db.QueryRowContext(ctx, "SELECT "+kindleJobCols+` FROM kindle_jobs
		WHERE user_id=? AND book_id=? AND status NOT IN (?, ?) ORDER BY id DESC LIMIT 1`,
		userID, bookID, KindleJobDone, KindleJobFailed)
	j, err := scanKindleJob(row)
	if err == sql.ErrNoRows {
		return nil, ErrNotFound
	}
	return j, err
}

// SetKindleJobStatus moves a job to a new state.
func (s *Store) SetKindleJobStatus(ctx context.Context, id int64, status string) error {
	_, err := s.db.ExecContext(ctx, "UPDATE kindle_jobs SET status=?, updated_at=? WHERE id=?",
		status, time.Now().UTC().Format(timeLayout), id)
	return err
}

// SetKindleJobProgress records conversion progress.
func (s *Store) SetKindleJobProgress(ctx context.Context, id int64, done, total int) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE kindle_jobs SET pages_done=?, pages_total=?, updated_at=? WHERE id=?",
		done, total, time.Now().UTC().Format(timeLayout), id)
	return err
}

// FinishKindleJob marks a job delivered, recording the size of the file that
// was uploaded.
func (s *Store) FinishKindleJob(ctx context.Context, id int64, size int64) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE kindle_jobs SET status=?, bytes=?, error='', updated_at=? WHERE id=?",
		KindleJobDone, size, time.Now().UTC().Format(timeLayout), id)
	return err
}

// FailKindleJob marks a job failed with a user-facing message.
func (s *Store) FailKindleJob(ctx context.Context, id int64, msg string) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE kindle_jobs SET status=?, error=?, updated_at=? WHERE id=?",
		KindleJobFailed, msg, time.Now().UTC().Format(timeLayout), id)
	return err
}

// FailStaleKindleJobs fails every job left mid-flight by a previous process.
// Jobs live in memory as goroutines, so anything still "running" at boot was
// killed by the restart; without this it would poll forever.
func (s *Store) FailStaleKindleJobs(ctx context.Context, msg string) error {
	_, err := s.db.ExecContext(ctx,
		"UPDATE kindle_jobs SET status=?, error=?, updated_at=? WHERE status IN (?, ?, ?)",
		KindleJobFailed, msg, time.Now().UTC().Format(timeLayout),
		KindleJobPending, KindleJobConverting, KindleJobUploading)
	return err
}
