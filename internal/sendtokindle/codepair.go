package sendtokindle

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"
)

// CodePair is linking in progress: the "enter this code at amazon.com/code"
// flow Amazon uses for TVs, which the Kindle for Android app's sign-in library
// also carries. The user signs in on any browser and types PublicCode at
// Marketplace.CodeURL; nothing has to be copied back, because this side polls
// Register until Amazon reports the code approved.
//
// PrivateCode is what proves this installation asked for PublicCode, and Serial
// becomes the device's: keep both server-side between NewCodePair and Register.
type CodePair struct {
	Marketplace *Marketplace
	Serial      string
	PublicCode  string        // shown to the user
	PrivateCode string        // proves this installation asked for PublicCode
	Expires     time.Time     // after this Amazon no longer accepts the code
	Interval    time.Duration // how often Amazon asks to be polled
}

var (
	// ErrPending means the code has not been entered yet; poll again after
	// CodePair.Interval.
	ErrPending = errors.New("sendtokindle: code not entered yet")

	// ErrCodeExpired means Amazon no longer accepts the code pair, whether it
	// timed out or was never valid. Start over with NewCodePair.
	ErrCodeExpired = errors.New("sendtokindle: code expired")
)

// defaultInterval is the poll interval when Amazon does not name one.
const defaultInterval = 5 * time.Second

// NewCodePair asks Amazon for a code to show the user. It creates nothing on
// the account: a device is only registered once the code is entered and
// Register succeeds.
func NewCodePair(ctx context.Context, m *Marketplace, opts ...Option) (*CodePair, error) {
	o := newOptions(opts)
	serial, err := newSerial()
	if err != nil {
		return nil, err
	}
	// The same device identity /auth/register will present; the app sends
	// its numeric version code here rather than the version name.
	body, _ := json.Marshal(map[string]any{
		"code_data": map[string]string{
			"domain":        "Device",
			"app_name":      appName,
			"app_version":   softwareVer,
			"device_model":  o.deviceName,
			"os_version":    o.osVersion(),
			"device_type":   deviceType,
			"device_serial": serial,
		},
	})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		"https://"+m.authHost+"/auth/create/codepair", bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	setPandaHeaders(req, m)
	b, err := send(o.http, req)
	if err != nil {
		return nil, err
	}
	var out struct {
		PublicCode  string `json:"public_code"`
		PrivateCode string `json:"private_code"`
		ExpiresIn   int    `json:"expires_in"`
		Interval    int    `json:"polling_interval_in_seconds"`
	}
	if err := json.Unmarshal(b, &out); err != nil {
		return nil, fmt.Errorf("sendtokindle: decoding codepair response: %w", err)
	}
	if out.PublicCode == "" || out.PrivateCode == "" {
		return nil, fmt.Errorf("sendtokindle: codepair response carried no code: %s", truncate(b))
	}
	p := &CodePair{
		Marketplace: m,
		Serial:      serial,
		PublicCode:  out.PublicCode,
		PrivateCode: out.PrivateCode,
		Expires:     time.Now().Add(time.Duration(out.ExpiresIn) * time.Second),
		Interval:    time.Duration(out.Interval) * time.Second,
	}
	if p.Interval <= 0 {
		p.Interval = defaultInterval
	}
	return p, nil
}

// Register makes one attempt to turn the code pair into a Device Credential.
// It returns ErrPending until the user has entered the code, and
// ErrCodeExpired once Amazon stops accepting it. Call it no more often than
// Interval.
func (p *CodePair) Register(ctx context.Context, opts ...Option) (*Client, error) {
	if time.Now().After(p.Expires) {
		return nil, ErrCodeExpired
	}
	o := newOptions(opts)
	cred, err := pandaRegister(ctx, p.Marketplace, o, p.Serial, map[string]any{
		"code_pair": map[string]string{
			"public_code":  p.PublicCode,
			"private_code": p.PrivateCode,
		},
	})
	if err != nil {
		return nil, codePairError(err)
	}
	return newClient(cred, o.http)
}

// codePairError translates how /auth/register answers a code pair it cannot
// redeem yet: 401 Unauthorized while the code is waiting to be entered, 400
// InvalidToken once it has lapsed or never existed.
func codePairError(err error) error {
	var apiErr *APIError
	if !errors.As(err, &apiErr) {
		return err
	}
	switch {
	case apiErr.Status == http.StatusUnauthorized:
		return ErrPending
	case apiErr.Status == http.StatusBadRequest && strings.Contains(apiErr.Body, "InvalidToken"):
		return ErrCodeExpired
	}
	return err
}
