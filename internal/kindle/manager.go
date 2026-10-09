package kindle

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"incipit/internal/appdb"
	"incipit/internal/sendtokindle"
)

// Formats Amazon accepts as-is. Anything else has to be converted first, and
// the only thing we know how to convert is a comic archive.
var passthroughFormats = map[string]bool{
	"EPUB": true, "PDF": true, "MOBI": true, "AZW": true, "AZW3": true,
	"DOC": true, "DOCX": true, "RTF": true, "TXT": true, "HTM": true, "HTML": true,
}

// jobTimeout bounds one delivery. Converting a 400-page volume and pushing
// 150 MB to Amazon is minutes of work, but not tens of minutes.
const jobTimeout = 45 * time.Minute

// maxConcurrentJobs caps conversions. Each one saturates a core re-encoding
// JPEGs, and the server still has pages to render for people reading.
const maxConcurrentJobs = 2

// Manager owns Send to Kindle for the server: the per-user link state, the
// encrypted credentials, and the background conversion/delivery jobs.
type Manager struct {
	store  *appdb.Store
	key    []byte
	tmpDir string
	sem    chan struct{}

	mu      sync.Mutex
	pending map[int64]pendingLink // userID → code awaiting entry at Amazon
}

type pendingLink struct {
	region   string
	pair     *sendtokindle.CodePair
	lastPoll time.Time // last time Amazon was asked about pair
}

// LinkPrompt is what the browser shows while linking: the code to type at URL,
// and how often to poll PollLink until it has been.
type LinkPrompt struct {
	URL       string    `json:"url"`
	Code      string    `json:"code"`
	ExpiresAt time.Time `json:"expiresAt"`
	Interval  int       `json:"interval"` // seconds between polls
}

// NewManager creates the manager. tmpDir holds converted EPUBs while they
// upload; leftovers from a previous process are swept at construction.
func NewManager(store *appdb.Store, key []byte, tmpDir string) *Manager {
	_ = os.MkdirAll(tmpDir, 0o700)
	sweepTemp(tmpDir)
	return &Manager{
		store:   store,
		key:     key,
		tmpDir:  tmpDir,
		sem:     make(chan struct{}, maxConcurrentJobs),
		pending: map[int64]pendingLink{},
	}
}

// Enabled reports whether credentials can be stored at all.
func (m *Manager) Enabled() bool { return m != nil && len(m.key) == 32 }

// ResetStaleJobs fails jobs that a restart orphaned. Call once at boot.
func (m *Manager) ResetStaleJobs(ctx context.Context) {
	if err := m.store.FailStaleKindleJobs(ctx, "interrupted by a server restart"); err != nil {
		slog.Warn("kindle: reset stale jobs", "error", err)
	}
}

// StartLink asks Amazon for a link code for the given marketplace and returns
// what the browser should show. An empty regionCode means DefaultRegion.
// Starting again replaces whatever code the user had pending.
func (m *Manager) StartLink(ctx context.Context, userID int64, regionCode string) (*LinkPrompt, error) {
	if !m.Enabled() {
		return nil, ErrNoKey
	}
	r, err := region(regionCode)
	if err != nil {
		return nil, err
	}
	l, err := StartLink(ctx, r)
	if err != nil {
		return nil, err
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	m.prunePendingLocked()
	m.pending[userID] = pendingLink{region: l.Region, pair: l.Pair}
	return &LinkPrompt{
		URL:       l.URL,
		Code:      l.Code,
		ExpiresAt: l.Pair.Expires,
		Interval:  int(l.Pair.Interval / time.Second),
	}, nil
}

// PollLink checks once whether the user has entered their code, and stores the
// credential when they have. It returns ErrLinkPending while they have not.
//
// Polls closer together than Amazon's interval are answered from here without
// a request. That also keeps two tabs polling at once from both redeeming the
// code, which would register the device twice.
func (m *Manager) PollLink(ctx context.Context, userID int64) (*Account, error) {
	if !m.Enabled() {
		return nil, ErrNoKey
	}
	m.mu.Lock()
	m.prunePendingLocked()
	p, ok := m.pending[userID]
	if !ok {
		m.mu.Unlock()
		return nil, errors.New("no code linking in progress — start again")
	}
	if time.Since(p.lastPoll) < p.pair.Interval {
		m.mu.Unlock()
		return nil, ErrLinkPending
	}
	p.lastPoll = time.Now()
	m.pending[userID] = p
	m.mu.Unlock()

	cred, acct, err := PollLink(ctx, p.pair)
	if err != nil {
		if errors.Is(err, ErrLinkExpired) {
			m.mu.Lock()
			delete(m.pending, userID)
			m.mu.Unlock()
		}
		return nil, err
	}
	return m.finishLink(ctx, userID, p, cred, acct)
}

// finishLink stores a new credential, encrypted, against the user.
func (m *Manager) finishLink(ctx context.Context, userID int64, p pendingLink, cred []byte, acct *Account) (*Account, error) {
	sealed, err := encrypt(m.key, cred)
	if err != nil {
		return nil, err
	}
	if err := m.store.SetKindleCred(ctx, userID, sealed, acct.Name); err != nil {
		return nil, err
	}
	m.mu.Lock()
	delete(m.pending, userID)
	m.mu.Unlock()
	slog.Info("kindle linked", "user", userID, "account", acct.Name,
		"homeRegion", acct.Region, "linkedVia", p.region)
	return acct, nil
}

// cred returns a user's decrypted credential.
func (m *Manager) cred(ctx context.Context, userID int64) ([]byte, error) {
	if !m.Enabled() {
		return nil, ErrNoKey
	}
	sealed, err := m.store.KindleCred(ctx, userID)
	if err != nil {
		return nil, err
	}
	if len(sealed) == 0 {
		return nil, ErrNotLinked
	}
	return decrypt(m.key, sealed)
}

// ErrNotLinked is returned when a user has no Kindle linked yet.
var ErrNotLinked = errors.New("no Kindle linked")

// Devices lists the user's Kindle devices and reading apps.
func (m *Manager) Devices(ctx context.Context, userID int64) ([]Device, error) {
	cred, err := m.cred(ctx, userID)
	if err != nil {
		return nil, err
	}
	return Devices(ctx, cred)
}

// Unlink deregisters with Amazon and forgets the credential. The local record
// is cleared even when the remote call fails, so a user is never stuck linked
// to a credential Amazon has already invalidated.
func (m *Manager) Unlink(ctx context.Context, userID int64) error {
	cred, err := m.cred(ctx, userID)
	if err == nil {
		if derr := Unlink(ctx, cred); derr != nil {
			slog.Warn("kindle: deregister", "user", userID, "error", derr)
		}
	}
	return m.store.ClearKindleCred(ctx, userID)
}

// Request is one book to deliver.
type Request struct {
	UserID int64
	BookID int64

	Title    string
	Author   string
	Language string

	// SourcePath is the book's file on disk and Format its Calibre format
	// (e.g. "CBZ"), as resolved by the caller.
	SourcePath string
	Format     string
}

// Enqueue starts a delivery in the background and returns the job to poll.
// An identical delivery already in flight is returned instead of a second one.
func (m *Manager) Enqueue(ctx context.Context, req Request) (*appdb.KindleJob, error) {
	if !m.Enabled() {
		return nil, ErrNoKey
	}
	format := strings.ToUpper(req.Format)
	if format != "CBZ" && !passthroughFormats[format] {
		return nil, fmt.Errorf("Kindle cannot read %s, and it is not a comic archive to convert", format)
	}
	// Fail fast on an unlinked account rather than queueing a job that cannot
	// possibly finish.
	if _, err := m.cred(ctx, req.UserID); err != nil {
		return nil, err
	}
	if existing, err := m.store.ActiveKindleJob(ctx, req.UserID, req.BookID); err == nil {
		return existing, nil
	}
	job, err := m.store.CreateKindleJob(ctx, req.UserID, req.BookID, req.Title)
	if err != nil {
		return nil, err
	}
	go m.run(*job, req, format)
	return job, nil
}

// Job returns a job if it belongs to the user.
func (m *Manager) Job(ctx context.Context, userID, jobID int64) (*appdb.KindleJob, error) {
	j, err := m.store.KindleJob(ctx, jobID)
	if err != nil {
		return nil, err
	}
	if j.UserID != userID {
		return nil, appdb.ErrNotFound
	}
	return j, nil
}

// Jobs lists a user's recent deliveries.
func (m *Manager) Jobs(ctx context.Context, userID int64, limit int) ([]appdb.KindleJob, error) {
	return m.store.KindleJobs(ctx, userID, limit)
}

// run performs one delivery. It deliberately uses its own context: the job
// outlives the HTTP request that started it.
func (m *Manager) run(job appdb.KindleJob, req Request, format string) {
	ctx, cancel := context.WithTimeout(context.Background(), jobTimeout)
	defer cancel()

	// Queue behind other conversions.
	select {
	case m.sem <- struct{}{}:
	case <-ctx.Done():
		m.fail(ctx, job.ID, "timed out waiting for a conversion slot")
		return
	}
	defer func() { <-m.sem }()

	defer func() {
		if r := recover(); r != nil {
			slog.Error("kindle: job panicked", "job", job.ID, "panic", r)
			m.fail(context.Background(), job.ID, "internal error during conversion")
		}
	}()

	cred, err := m.cred(ctx, req.UserID)
	if err != nil {
		m.fail(ctx, job.ID, err.Error())
		return
	}

	sendPath := req.SourcePath
	sendFormat := format

	if format == "CBZ" {
		_ = m.store.SetKindleJobStatus(ctx, job.ID, appdb.KindleJobConverting)
		built, err := m.convert(ctx, job.ID, req)
		if err != nil {
			m.fail(ctx, job.ID, err.Error())
			return
		}
		defer os.Remove(built.Path)
		sendPath = built.Path
		sendFormat = "EPUB"
		_ = m.store.SetKindleJobProgress(ctx, job.ID, built.Pages, built.Pages)
	} else if info, serr := os.Stat(sendPath); serr == nil && info.Size() > MaxUploadBytes {
		m.fail(ctx, job.ID, fmt.Sprintf("the file is %d MB; Amazon's limit is %d MB",
			info.Size()>>20, int64(MaxUploadBytes)>>20))
		return
	}

	_ = m.store.SetKindleJobStatus(ctx, job.ID, appdb.KindleJobUploading)

	target, _ := m.targetDevice(ctx, req.UserID)
	err = Send(ctx, cred, Delivery{
		Path:   sendPath,
		Title:  req.Title,
		Author: req.Author,
		Target: target,
	})
	if err != nil {
		m.fail(ctx, job.ID, err.Error())
		return
	}
	var size int64
	if info, serr := os.Stat(sendPath); serr == nil {
		size = info.Size()
	}
	if err := m.store.FinishKindleJob(ctx, job.ID, size); err != nil {
		slog.Warn("kindle: finish job", "job", job.ID, "error", err)
	}
	slog.Info("kindle delivered", "job", job.ID, "user", req.UserID, "book", req.BookID,
		"format", sendFormat, "bytes", size)
}

// shrinkSteps are the fallbacks tried, in order, when a book does not fit
// Amazon's upload limit. Resolution is what keeps small lettering readable, so
// the first step gives up image quality to keep the page size, and only the
// last one scales pages down and drops colour.
var shrinkSteps = []Options{
	{Recompress: true, Quality: 72},
	{MaxDim: 1200, Quality: 70, Grayscale: true},
}

// convert builds the EPUB, rebuilding smaller if the result would not fit.
// Rebuilding costs real CPU, but the alternative is telling someone their
// 500-page anthology cannot be sent at all.
func (m *Manager) convert(ctx context.Context, jobID int64, req Request) (*Result, error) {
	base := Options{
		Title:    req.Title,
		Author:   req.Author,
		Language: req.Language,
		OnPage: func(done, total int) {
			// Every tenth page is frequent enough for a progress bar, and keeps
			// a 400-page book from issuing 400 writes.
			if done == total || done%10 == 0 {
				_ = m.store.SetKindleJobProgress(ctx, jobID, done, total)
			}
		},
	}

	built, err := BuildEPUB(req.SourcePath, m.tmpDir, base)
	if err != nil {
		return nil, err
	}
	for _, step := range shrinkSteps {
		if built.Size <= MaxUploadBytes {
			return built, nil
		}
		slog.Info("kindle: too large, rebuilding smaller",
			"job", jobID, "bytes", built.Size, "maxDim", step.MaxDim, "quality", step.Quality)
		os.Remove(built.Path)

		opts := base
		opts.Recompress = step.Recompress
		opts.MaxDim = step.MaxDim
		opts.Quality = step.Quality
		opts.Grayscale = step.Grayscale
		if built, err = BuildEPUB(req.SourcePath, m.tmpDir, opts); err != nil {
			return nil, err
		}
	}
	if built.Size > MaxUploadBytes {
		os.Remove(built.Path)
		return nil, fmt.Errorf("even downscaled the book is %d MB, over Amazon's %d MB limit",
			built.Size>>20, int64(MaxUploadBytes)>>20)
	}
	return built, nil
}

// targetDevice returns the user's chosen delivery target ("" = all devices).
func (m *Manager) targetDevice(ctx context.Context, userID int64) (string, error) {
	u, err := m.store.GetUser(ctx, userID)
	if err != nil {
		return "", err
	}
	return u.KindleDevice, nil
}

func (m *Manager) fail(ctx context.Context, jobID int64, msg string) {
	if err := m.store.FailKindleJob(ctx, jobID, msg); err != nil {
		slog.Warn("kindle: fail job", "job", jobID, "error", err)
	}
	slog.Warn("kindle: job failed", "job", jobID, "reason", msg)
}

func (m *Manager) prunePendingLocked() {
	for id, p := range m.pending {
		if time.Now().After(p.pair.Expires) {
			delete(m.pending, id)
		}
	}
}

// sweepTemp removes EPUBs left behind by a process that died mid-upload.
func sweepTemp(dir string) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return
	}
	for _, e := range entries {
		if !e.IsDir() && strings.HasPrefix(e.Name(), "kindle-") {
			_ = os.Remove(filepath.Join(dir, e.Name()))
		}
	}
}
