package kindle

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"net/http"
	"os"
	"time"

	"incipit/internal/sendtokindle"
)

// Linking is a code link in progress: the user types Code at URL, and the
// server polls Amazon with Pair until the code is approved. The pair's private
// code is half the credential, so Pair stays server-side; only URL and Code go
// to the browser.
type Linking struct {
	URL    string
	Code   string
	Region string
	Pair   *sendtokindle.CodePair
}

// ErrLinkPending means the code has not been entered yet.
var ErrLinkPending = errors.New("waiting for the code to be entered on Amazon")

// ErrLinkExpired means the code lapsed before it was entered.
var ErrLinkExpired = errors.New("the code expired before it was entered — start again")

// Account describes a linked Amazon account, without any secret.
type Account struct {
	Name   string `json:"name"`
	Region string `json:"region"`
	Serial string `json:"serial"`
}

// Device is a Kindle device or reading app registered to the account.
type Device struct {
	Name   string `json:"name"`
	Serial string `json:"serial"`
}

// deliveryClient is the HTTP client used for Amazon calls. Uploading a large
// book over a slow link takes a while, so there is no overall timeout — the
// context carries the deadline instead.
var deliveryClient = &http.Client{
	Transport: &http.Transport{
		TLSHandshakeTimeout:   15 * time.Second,
		ResponseHeaderTimeout: 2 * time.Minute,
	},
}

// StartLink asks Amazon for a code for the user to enter at the marketplace's
// code page; PollLink then finishes linking once they have.
func StartLink(ctx context.Context, m *sendtokindle.Marketplace) (*Linking, error) {
	p, err := sendtokindle.NewCodePair(ctx, m, linkOptions()...)
	if err != nil {
		return nil, fmt.Errorf("request a code from Amazon: %w", err)
	}
	return &Linking{URL: m.CodeURL(), Code: p.PublicCode, Region: m.Code, Pair: p}, nil
}

// PollLink makes one attempt to finish code linking. It returns ErrLinkPending
// until the user has entered the code, and ErrLinkExpired once it has lapsed.
func PollLink(ctx context.Context, p *sendtokindle.CodePair) ([]byte, *Account, error) {
	c, err := p.Register(ctx, linkOptions()...)
	switch {
	case errors.Is(err, sendtokindle.ErrPending):
		return nil, nil, ErrLinkPending
	case errors.Is(err, sendtokindle.ErrCodeExpired):
		return nil, nil, ErrLinkExpired
	case err != nil:
		return nil, nil, fmt.Errorf("register with Amazon: %w", err)
	}
	return linked(c)
}

// linkOptions is the device identity incipit registers as.
func linkOptions() []sendtokindle.Option {
	return []sendtokindle.Option{
		sendtokindle.WithDeviceName("incipit"),
		sendtokindle.WithHTTPClient(deliveryClient),
	}
}

// linked serialises a freshly registered client into the credential to store.
func linked(c *sendtokindle.Client) ([]byte, *Account, error) {
	var buf bytes.Buffer
	if err := c.Marshal(&buf); err != nil {
		return nil, nil, err
	}
	return buf.Bytes(), &Account{Name: c.AccountName(), Region: c.HomeRegion(), Serial: c.Serial()}, nil
}

// client restores a Send to Kindle client from a stored credential.
func client(cred []byte) (*sendtokindle.Client, error) {
	c, err := sendtokindle.Load(bytes.NewReader(cred))
	if err != nil {
		return nil, fmt.Errorf("load Kindle credential: %w", err)
	}
	c.SetHTTPClient(deliveryClient)
	return c, nil
}

// Devices lists the Kindles and reading apps a credential can deliver to.
func Devices(ctx context.Context, cred []byte) ([]Device, error) {
	c, err := client(cred)
	if err != nil {
		return nil, err
	}
	owned, err := c.Devices(ctx)
	if err != nil {
		return nil, err
	}
	out := make([]Device, 0, len(owned))
	for _, d := range owned {
		out = append(out, Device{Name: d.Name, Serial: d.Serial})
	}
	return out, nil
}

// AccountInfo reads the non-secret facts out of a stored credential.
func AccountInfo(cred []byte) (*Account, error) {
	c, err := client(cred)
	if err != nil {
		return nil, err
	}
	return &Account{Name: c.AccountName(), Region: c.HomeRegion(), Serial: c.Serial()}, nil
}

// Unlink deregisters the credential's device with Amazon. The caller deletes
// the stored copy regardless of the outcome: a credential we have thrown away
// is unlinked from our side either way.
func Unlink(ctx context.Context, cred []byte) error {
	c, err := client(cred)
	if err != nil {
		return err
	}
	return c.Deregister(ctx)
}

// Delivery is one file to hand to Amazon.
type Delivery struct {
	Path   string // EPUB on disk
	Title  string
	Author string
	Target string // device serial; "" delivers to every device on the account
}

// Send uploads a file and asks Amazon to convert and deliver it. A failure
// part-way leaves no document on any device.
func Send(ctx context.Context, cred []byte, d Delivery) error {
	c, err := client(cred)
	if err != nil {
		return err
	}
	f, err := os.Open(d.Path)
	if err != nil {
		return err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return err
	}
	if info.Size() > MaxUploadBytes {
		return fmt.Errorf("converted file is %d MB; Amazon's limit is %d MB",
			info.Size()>>20, int64(MaxUploadBytes)>>20)
	}
	doc := sendtokindle.Document{
		Content: f,
		Size:    info.Size(),
		Title:   d.Title,
		Author:  d.Author,
		Format:  "EPUB",
	}
	if d.Target != "" {
		doc.Targets = []string{d.Target}
	}
	if err := c.Send(ctx, doc); err != nil {
		var apiErr *sendtokindle.APIError
		if errors.As(err, &apiErr) && apiErr.Status == http.StatusUnauthorized {
			return errors.New("Amazon rejected the stored credential — unlink and link again")
		}
		return err
	}
	return nil
}
