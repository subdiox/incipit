package appdb

import "time"

// UserSource identifies how a user authenticates.
type UserSource string

const (
	SourceLocal UserSource = "local"
	SourceLDAP  UserSource = "ldap"
	SourceProxy UserSource = "proxy"
)

// User is an Incipit account. PasswordHash is empty for externally-authenticated
// users (LDAP, reverse-proxy).
type User struct {
	ID           int64      `json:"id"`
	Username     string     `json:"username"`
	PasswordHash string     `json:"-"`
	IsAdmin      bool       `json:"isAdmin"`
	Source       UserSource `json:"source"`
	CanDownload  bool       `json:"canDownload"`
	CanUpload    bool       `json:"canUpload"`
	CanEdit      bool       `json:"canEdit"`
	Language     string     `json:"language"` // UI language: "" (unset — follow the browser) | "en" | "ja"
	PageSize     int        `json:"pageSize"` // library page size preference
	Sort         string     `json:"sort"`      // library sort field (shared across pages)
	SortOrder    string     `json:"sortOrder"` // "asc" | "desc"
	GroupSeries  bool       `json:"groupSeries"` // group volumes into series tiles
	ShowRecommended bool    `json:"showRecommended"` // show the home "Recommended for you" shelf
	ShowHistory     bool    `json:"showHistory"`     // show the home "Continue reading" shelf
	// Send to Kindle. The device credential itself is never loaded here — only
	// whether one exists, plus the non-secret bits the UI displays.
	KindleLinked  bool   `json:"kindleLinked"`
	KindleDevice  string `json:"kindleDevice"`  // target device serial ("" = all devices)
	KindleAccount string `json:"kindleAccount"` // Amazon account holder's name
	CreatedAt    time.Time  `json:"createdAt"`
}

// Session is a server-side session record keyed by an opaque token.
type Session struct {
	ID        string
	UserID    int64
	CreatedAt time.Time
	ExpiresAt time.Time
}

// Shelf is a user-owned collection of books.
type Shelf struct {
	ID          int64     `json:"id"`
	UserID      int64     `json:"userId"`
	OwnerName   string    `json:"ownerName"` // username of the shelf's owner
	Name        string    `json:"name"`
	IsPublic    bool      `json:"isPublic"`
	IsDefault   bool      `json:"isDefault"` // the built-in per-user Favorites shelf (undeletable)
	CreatedAt   time.Time `json:"createdAt"`
	BookCount   int       `json:"bookCount"`
	SeriesCount int       `json:"seriesCount"`
}

// Progress is a user's reading position in a book.
type Progress struct {
	UserID     int64     `json:"-"`
	BookID     int64     `json:"bookId"`
	Format     string    `json:"format"`
	Page       int       `json:"page"`
	TotalPages int       `json:"totalPages"`
	UpdatedAt  time.Time `json:"updatedAt"`
}

// PageCacheEntry caches a CBZ's ordered page list so we avoid re-scanning the
// archive's central directory on every read.
type PageCacheEntry struct {
	BookID    int64
	Format    string
	FilePath  string
	Pages     []string
	PageCount int
	MTime     int64
	Size      int64
	ScannedAt time.Time
}

const timeLayout = time.RFC3339Nano
