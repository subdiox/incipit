package sendtokindle

import (
	"bytes"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/pem"
	"errors"
	"hash/crc32"
	"io"
	"strings"
	"testing"
	"time"
)

func TestParsePrivateKeyShapes(t *testing.T) {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	pkcs1DER := x509.MarshalPKCS1PrivateKey(key)
	pkcs8DER, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatal(err)
	}
	pkcs1PEM := string(pem.EncodeToMemory(&pem.Block{Type: "RSA PRIVATE KEY", Bytes: pkcs1DER}))
	pkcs8PEM := string(pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: pkcs8DER}))

	for name, in := range map[string]string{
		"pkcs1-pem":        pkcs1PEM,
		"pkcs8-pem":        pkcs8PEM,
		"pkcs1-base64-der": base64.StdEncoding.EncodeToString(pkcs1DER),
		"pkcs8-base64-der": base64.StdEncoding.EncodeToString(pkcs8DER),
	} {
		got, err := parsePrivateKey(in)
		if err != nil {
			t.Errorf("%s: %v", name, err)
			continue
		}
		if got.N.Cmp(key.N) != 0 {
			t.Errorf("%s: parsed a different key", name)
		}
	}
	if _, err := parsePrivateKey("not a key"); err == nil {
		t.Error("expected error on garbage input")
	}
}

func TestCredentialRoundTrip(t *testing.T) {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	cred := credential{
		Version: 1, Marketplace: "jp",
		PrivateKey: encodePrivateKeyPEM(key),
		ADPToken:   "adp-token", Serial: "SER123",
		DeviceName: "incipit", AccountName: "Test User", HomeRegion: "FE",
	}
	c, err := newClient(cred, nil)
	if err != nil {
		t.Fatal(err)
	}
	var buf bytes.Buffer
	if err := c.Marshal(&buf); err != nil {
		t.Fatal(err)
	}
	got, err := Load(&buf)
	if err != nil {
		t.Fatal(err)
	}
	if got.Serial() != "SER123" || got.MarketplaceCode() != "jp" || got.AccountName() != "Test User" {
		t.Errorf("round trip lost fields: %+v", got.cred)
	}
}

func TestCredentialUnknownMarketplace(t *testing.T) {
	key, _ := rsa.GenerateKey(rand.Reader, 2048)
	_, err := newClient(credential{Version: 1, Marketplace: "atlantis", PrivateKey: encodePrivateKeyPEM(key), ADPToken: "t"}, nil)
	if err == nil {
		t.Error("expected error for unknown marketplace")
	}
}

// TestDigestScheme checks the ADP signature verifies against the bare SHA-256
// digest with no DigestInfo prefix — the detail Amazon is strict about.
func TestDigestScheme(t *testing.T) {
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	const method, path, body, adp = "POST", "/GetUploadUrl", `{"fileSize":1}`, "ADPTOKEN"
	v, err := digest(key, adp, method, path, body)
	if err != nil {
		t.Fatal(err)
	}
	parts := strings.SplitN(v, ":", 2)
	if len(parts) != 2 {
		t.Fatalf("digest %q not in sig:date form", v)
	}
	sig, err := base64.StdEncoding.DecodeString(parts[0])
	if err != nil {
		t.Fatalf("signature not base64: %v", err)
	}
	sum := sha256.Sum256([]byte(strings.Join([]string{method, path, parts[1], body, adp}, "\n")))
	if err := rsa.VerifyPKCS1v15(&key.PublicKey, crypto.Hash(0), sum[:], sig); err != nil {
		t.Errorf("signature does not verify over bare digest: %v", err)
	}
	// And it must NOT verify when a DigestInfo prefix is assumed.
	if err := rsa.VerifyPKCS1v15(&key.PublicKey, crypto.SHA256, sum[:], sig); err == nil {
		t.Error("signature unexpectedly verified as SHA256-with-DigestInfo")
	}
}

// The Android backend sends the file's CRC32, so it is computed from a seekable
// reader and the reader must come back rewound for the upload.
func TestChecksumRewinds(t *testing.T) {
	data := []byte("not really an epub")
	r := bytes.NewReader(data)
	sum, err := checksum(Document{Content: r, Size: int64(len(data))})
	if err != nil {
		t.Fatal(err)
	}
	if want := crc32.ChecksumIEEE(data); sum != want {
		t.Errorf("checksum = %08x, want %08x", sum, want)
	}
	rest, _ := io.ReadAll(r)
	if !bytes.Equal(rest, data) {
		t.Error("reader was not rewound after the checksum")
	}

	// A reader that cannot seek is streamed once, so it gets no checksum.
	if sum, err := checksum(Document{Content: io.NopCloser(bytes.NewReader(data)), Size: int64(len(data))}); err != nil || sum != 0 {
		t.Errorf("non-seekable reader: sum=%d err=%v, want 0, nil", sum, err)
	}
}

// /auth/register answers an unredeemable code pair in two ways that must not be
// confused: 401 while the user has yet to type the code (keep polling), 400
// InvalidToken once it has lapsed (start over). Bodies are as Amazon sent them.
func TestCodePairErrorMapping(t *testing.T) {
	pending := &APIError{Status: 401, Path: "/auth/register",
		Body: `{"response":{"error":{"code":"Unauthorized","message":"The request is not authorized."}}}`}
	if err := codePairError(pending); !errors.Is(err, ErrPending) {
		t.Errorf("401 = %v, want ErrPending", err)
	}
	lapsed := &APIError{Status: 400, Path: "/auth/register",
		Body: `{"response":{"error":{"code":"InvalidToken","message":"One or more tokens are invalid."}}}`}
	if err := codePairError(lapsed); !errors.Is(err, ErrCodeExpired) {
		t.Errorf("400 InvalidToken = %v, want ErrCodeExpired", err)
	}
	// Any other failure is reported as itself, not swallowed as "pending".
	other := &APIError{Status: 400, Body: `{"response":{"error":{"code":"InvalidValue"}}}`}
	if err := codePairError(other); errors.Is(err, ErrPending) || errors.Is(err, ErrCodeExpired) {
		t.Errorf("400 InvalidValue = %v, want it passed through", err)
	}
}

func TestCodePairScope(t *testing.T) {
	// Every marketplace links by code, each on its own realm's page: a Japanese
	// account does not exist on amazon.com, so the hosts must not be shared.
	for _, m := range Marketplaces {
		if !strings.HasPrefix(m.CodeURL(), "https://") || m.authHost == "" {
			t.Errorf("%s: code URL %q, auth host %q", m.Code, m.CodeURL(), m.authHost)
		}
	}
	if Global.authHost == Japan.authHost || Global.CodeURL() == Japan.CodeURL() {
		t.Error("Global and Japan share an identity host or code page")
	}
	// A lapsed pair is refused locally rather than spending a request on it.
	p := &CodePair{Marketplace: Japan, Expires: time.Now().Add(-time.Second)}
	if _, err := p.Register(t.Context()); !errors.Is(err, ErrCodeExpired) {
		t.Errorf("expired Register = %v, want ErrCodeExpired", err)
	}
}
