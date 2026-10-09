package kindle

import (
	"errors"
	"testing"
	"time"

	"incipit/internal/sendtokindle"
)

// Two tabs polling at once must not both redeem the code — that would register
// the device twice. A poll inside Amazon's interval is answered locally, so
// this needs no network.
func TestPollLinkThrottles(t *testing.T) {
	m := &Manager{key: make([]byte, 32), pending: map[int64]pendingLink{}}
	pair := &sendtokindle.CodePair{
		Marketplace: sendtokindle.Japan,
		Expires:     time.Now().Add(10 * time.Minute),
		Interval:    time.Hour,
	}
	m.pending[1] = pendingLink{region: "jp", pair: pair, lastPoll: time.Now()}
	if _, err := m.PollLink(t.Context(), 1); !errors.Is(err, ErrLinkPending) {
		t.Fatalf("poll inside the interval = %v, want ErrLinkPending", err)
	}

	// Nothing pending is a start-again error, not "pending" forever.
	if _, err := m.PollLink(t.Context(), 2); err == nil || errors.Is(err, ErrLinkPending) {
		t.Fatalf("polling with nothing pending = %v, want a start-again error", err)
	}

	// A lapsed code is pruned rather than polled.
	m.pending[3] = pendingLink{region: "jp",
		pair: &sendtokindle.CodePair{Marketplace: sendtokindle.Japan, Expires: time.Now().Add(-time.Second), Interval: time.Second}}
	if _, err := m.PollLink(t.Context(), 3); err == nil || errors.Is(err, ErrLinkPending) {
		t.Fatalf("polling a lapsed code = %v, want a start-again error", err)
	}
}
