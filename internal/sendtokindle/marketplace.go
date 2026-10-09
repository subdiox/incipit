// Package sendtokindle is a clean-room client for Amazon's Send to Kindle
// service that works in both the amazon.com and amazon.co.jp realms.
//
// Amazon publishes no API. The protocol is reverse-engineered from the Kindle
// for Android application, whose sign-in library carries the TV-style "enter
// this code at amazon.com/code" linking and whose share target delivers through
// kd.amazon.com. Code linking was verified on a live Japanese account on
// 2026-10-09; the amazon.com realm issues codes too but has not been linked.
// It is unofficial and unaffiliated with Amazon, which may change or break it
// without notice.
//
// Every realm ends at the same credential — an ADP token plus an RSA private
// key that signs every later request — so only the identity host and the page
// the user types the code on differ per Marketplace.
//
// Usage is two phases. Linking happens once:
//
//	p, _ := sendtokindle.NewCodePair(ctx, sendtokindle.Japan)
//	fmt.Println(p.Marketplace.CodeURL(), p.PublicCode) // user enters it there
//	client, err := p.Register(ctx) // poll every p.Interval while ErrPending
//	client.Marshal(f)              // persist; it is a long-lived credential
//
// Delivery then needs no user:
//
//	client, _ := sendtokindle.Load(f)
//	devices, _ := client.Devices(ctx)
//	client.Send(ctx, sendtokindle.Document{...})
//
// The package performs no file I/O and reads no configuration: credentials
// serialise to an io.Writer and knobs are functional options.
package sendtokindle

import (
	"fmt"
	"strings"
)

// Marketplace is an Amazon realm: where its accounts are registered and where
// they enter a link code. The device identity is the Kindle for Android app's
// in every realm; only the hosts differ.
//
// The fields are unexported because the identity is a coherent,
// reverse-engineered fingerprint: changing one in isolation breaks
// registration or delivery. Use the predefined Global and Japan values.
type Marketplace struct {
	// Code is a stable short identifier stored in the credential; Label is for
	// display.
	Code  string
	Label string

	authHost string // api.amazon.*: /auth/create/codepair and /auth/register
	codeURL  string // the page where the user enters the public code
	language string // Accept-Language; Amazon names the device in this language
}

// The Kindle for Android identity, shared by every marketplace. Read from the
// 8.157 Play build.
const (
	deviceType = "A3VNNDO1I14V03"
	// appName is the package name registration reports. Delivery's
	// clientInfo.appName is a fixed enum instead, where this app is
	// deliveryAppName; sending the package name there is an HTTP 400.
	appName         = "com.amazon.kindle"
	deliveryAppName = "S2KAndroid"
	appVersion      = "8.157.0.100"
	// softwareVer is the numeric version code, which code-pair creation
	// reports as app_version.
	softwareVer = "1286516200"
	defaultOS   = "Android"
	osArch      = "aarch64"

	// deliveryHost serves every realm; the credential says whose account.
	deliveryHost = "kd.amazon.com"
	// firsHost answers deregistration for every realm.
	firsHost = "firs-ta-g7g.amazon.com"
)

// Global is the amazon.com realm, for accounts registered outside Japan.
var Global = &Marketplace{
	Code:     "global",
	Label:    "グローバル (amazon.com)",
	authHost: "api.amazon.com",
	codeURL:  "https://www.amazon.com/a/code",
	language: "en-US",
}

// Japan is the amazon.co.jp realm. A Japanese account does not exist in the
// amazon.com realm, so it has to link here.
var Japan = &Marketplace{
	Code:     "jp",
	Label:    "日本 (amazon.co.jp)",
	authHost: "api.amazon.co.jp",
	codeURL:  "https://www.amazon.co.jp/a/code",
	language: "ja-JP",
}

// Marketplaces are the supported realms, in display order.
var Marketplaces = []*Marketplace{Global, Japan}

// Lookup returns a Marketplace by its Code.
func Lookup(code string) (*Marketplace, error) {
	for _, m := range Marketplaces {
		if m.Code == code {
			return m, nil
		}
	}
	codes := make([]string, 0, len(Marketplaces))
	for _, m := range Marketplaces {
		codes = append(codes, m.Code)
	}
	return nil, fmt.Errorf("sendtokindle: unknown marketplace %q (want one of %s)",
		code, strings.Join(codes, ", "))
}

// CodeURL is the page where the user types the code from NewCodePair.
func (m *Marketplace) CodeURL() string { return m.codeURL }
