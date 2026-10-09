package httpapi

import (
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"

	"incipit/internal/appdb"
	"incipit/internal/calibre"
	"incipit/internal/kindle"
)

// kindleStatus is what the account page needs to decide between "link your
// Kindle" and "send". It avoids calling Amazon so the page stays instant.
type kindleStatus struct {
	Enabled bool   `json:"enabled"` // the server can store credentials at all
	Linked  bool   `json:"linked"`
	Account string `json:"account"`
	Device  string `json:"device"` // chosen target serial; "" = all devices

	// Marketplaces to offer at link time, and which one to preselect.
	Regions       []kindle.Region `json:"regions"`
	DefaultRegion string          `json:"defaultRegion"`
}

func (s *Server) handleKindleStatus(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	writeJSON(w, http.StatusOK, kindleStatus{
		Enabled:       s.kindle.Enabled(),
		Linked:        u.KindleLinked,
		Account:       u.KindleAccount,
		Device:        u.KindleDevice,
		Regions:       kindle.Regions,
		DefaultRegion: kindle.DefaultRegion,
	})
}

// handleKindleLinkStart asks Amazon for a link code and returns it with the
// page to type it on; the page then polls handleKindleLinkPoll. The pair's
// private code stays on the server: it is half of the credential.
func (s *Server) handleKindleLinkStart(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	// The marketplace is a query parameter rather than a body so the endpoint
	// stays a plain POST with no payload to validate.
	prompt, err := s.kindle.StartLink(r.Context(), u.ID, strings.TrimSpace(r.URL.Query().Get("region")))
	if err != nil {
		writeKindleError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, prompt)
}

// handleKindleLinkPoll is polled while the user types their code at Amazon:
// 202 {"pending": true} until they have, then the linked account.
func (s *Server) handleKindleLinkPoll(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	acct, err := s.kindle.PollLink(r.Context(), u.ID)
	if errors.Is(err, kindle.ErrLinkPending) {
		writeJSON(w, http.StatusAccepted, map[string]bool{"pending": true})
		return
	}
	if err != nil {
		writeKindleError(w, err)
		return
	}
	s.writeLinked(w, r, u.ID, acct)
}

// writeLinked answers a finished link. Amazon's device list needs a round
// trip; it is served with the result so the UI can offer a target straight
// away.
func (s *Server) writeLinked(w http.ResponseWriter, r *http.Request, userID int64, acct *kindle.Account) {
	devices, err := s.kindle.Devices(r.Context(), userID)
	if err != nil {
		devices = nil
	}
	writeJSON(w, http.StatusOK, map[string]any{"account": acct, "devices": devices})
}

func (s *Server) handleKindleDevices(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	devices, err := s.kindle.Devices(r.Context(), u.ID)
	if err != nil {
		writeKindleError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, devices)
}

// handleKindleSetDevice chooses which device deliveries go to.
func (s *Server) handleKindleSetDevice(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	var body struct {
		Device *string `json:"device"`
	}
	if err := decodeJSON(r, &body); err != nil || body.Device == nil {
		writeError(w, http.StatusBadRequest, "invalid body")
		return
	}
	if err := s.store.SetKindleDevice(r.Context(), u.ID, strings.TrimSpace(*body.Device)); err != nil {
		writeError(w, http.StatusInternalServerError, "save device")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleKindleUnlink(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	if err := s.kindle.Unlink(r.Context(), u.ID); err != nil {
		writeKindleError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// handleSendToKindle queues a book for delivery. It is gated on the download
// permission: sending a book off the server is a download by another route.
func (s *Server) handleSendToKindle(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	if !u.CanDownload {
		writeError(w, http.StatusForbidden, "download not permitted")
		return
	}
	b, ok := s.bookFromURL(w, r)
	if !ok {
		return
	}
	path, format, err := s.resolvePrimaryFile(b)
	if err != nil {
		writeError(w, http.StatusNotFound, "no file to send")
		return
	}
	job, err := s.kindle.Enqueue(r.Context(), kindle.Request{
		UserID:     u.ID,
		BookID:     b.ID,
		Title:      b.Title,
		Author:     authorNames(b),
		Language:   firstLanguage(b),
		SourcePath: path,
		Format:     format,
	})
	if err != nil {
		writeKindleError(w, err)
		return
	}
	writeJSON(w, http.StatusAccepted, job)
}

func (s *Server) handleKindleJob(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	id, err := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid job id")
		return
	}
	job, err := s.kindle.Job(r.Context(), u.ID, id)
	if err != nil {
		writeError(w, http.StatusNotFound, "job not found")
		return
	}
	writeJSON(w, http.StatusOK, job)
}

func (s *Server) handleKindleJobs(w http.ResponseWriter, r *http.Request) {
	u := kindleUser(w, r)
	if u == nil {
		return
	}
	jobs, err := s.kindle.Jobs(r.Context(), u.ID, 20)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "list jobs")
		return
	}
	if jobs == nil {
		jobs = []appdb.KindleJob{}
	}
	writeJSON(w, http.StatusOK, jobs)
}

// writeKindleError maps the manager's errors onto status codes. Amazon's side
// is unofficial and can fail in ways we cannot classify, so anything unknown
// becomes a 502 with the message passed through — the user is better served by
// what Amazon said than by "internal error".
func writeKindleError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, kindle.ErrNoKey):
		writeError(w, http.StatusServiceUnavailable, "Send to Kindle is not configured on this server")
	case errors.Is(err, kindle.ErrLinkExpired):
		writeError(w, http.StatusGone, err.Error())
	case errors.Is(err, kindle.ErrNotLinked), errors.Is(err, appdb.ErrNotFound):
		writeError(w, http.StatusPreconditionRequired, "no Kindle linked to this account")
	default:
		writeError(w, http.StatusBadGateway, err.Error())
	}
}

// kindleUser returns the authenticated user, writing a 401 and returning nil
// when there is none. Every Kindle endpoint is per-account, so none of them can
// do anything without one.
func kindleUser(w http.ResponseWriter, r *http.Request) *appdb.User {
	u := currentUser(r)
	if u == nil {
		writeError(w, http.StatusUnauthorized, "not authenticated")
	}
	return u
}

// authorNames joins a book's authors the way Calibre displays them.
func authorNames(b *calibre.Book) string {
	names := make([]string, 0, len(b.Authors))
	for _, a := range b.Authors {
		if a.Name != "" {
			names = append(names, a.Name)
		}
	}
	return strings.Join(names, ", ")
}

func firstLanguage(b *calibre.Book) string {
	if len(b.Languages) > 0 {
		return b.Languages[0]
	}
	return ""
}
