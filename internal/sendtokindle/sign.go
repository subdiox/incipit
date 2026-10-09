package sendtokindle

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/pem"
	"errors"
	"fmt"
	"strings"
	"time"
)

// digest produces the X-ADP-Request-Digest header value for a request.
//
// The signed string is method, path, ISO-8601 UTC date, body and the ADP token
// joined by newlines; the signature is PKCS#1 v1.5 over a *bare* SHA-256 digest
// (no ASN.1 DigestInfo prefix), which crypto.Hash(0) selects. Using
// crypto.SHA256 instead prepends the DigestInfo header and Amazon rejects the
// request. The header carries the signature and the same date, colon-separated.
//
// This scheme is identical across stkservice.amazon.com and kd.amazon.com.
func digest(key *rsa.PrivateKey, adpToken, method, path, body string) (string, error) {
	date := time.Now().UTC().Format("2006-01-02T15:04:05Z")
	sum := sha256.Sum256([]byte(strings.Join(
		[]string{method, path, date, body, adpToken}, "\n")))
	sig, err := rsa.SignPKCS1v15(rand.Reader, key, crypto.Hash(0), sum[:])
	if err != nil {
		return "", fmt.Errorf("sendtokindle: signing request: %w", err)
	}
	return base64.StdEncoding.EncodeToString(sig) + ":" + date, nil
}

// parsePrivateKey accepts the several shapes Amazon's two registration
// endpoints return a device private key in — PEM (PKCS#1 or PKCS#8) or bare
// base64-encoded DER (PKCS#1 or PKCS#8) — and returns the RSA key.
func parsePrivateKey(s string) (*rsa.PrivateKey, error) {
	s = strings.TrimSpace(s)
	if blk, _ := pem.Decode([]byte(s)); blk != nil {
		return parseDER(blk.Bytes)
	}
	der, err := base64.StdEncoding.DecodeString(stripSpace(s))
	if err != nil {
		return nil, errors.New("sendtokindle: device private key is neither PEM nor base64 DER")
	}
	return parseDER(der)
}

func parseDER(der []byte) (*rsa.PrivateKey, error) {
	if k, err := x509.ParsePKCS1PrivateKey(der); err == nil {
		return k, nil
	}
	k8, err := x509.ParsePKCS8PrivateKey(der)
	if err != nil {
		return nil, fmt.Errorf("sendtokindle: parsing device private key: %w", err)
	}
	rsaKey, ok := k8.(*rsa.PrivateKey)
	if !ok {
		return nil, fmt.Errorf("sendtokindle: device private key is %T, not RSA", k8)
	}
	return rsaKey, nil
}

// encodePrivateKeyPEM normalises an RSA key to PKCS#1 PEM for storage, so the
// stored credential is uniform regardless of which realm produced it.
func encodePrivateKeyPEM(key *rsa.PrivateKey) string {
	return string(pem.EncodeToMemory(&pem.Block{
		Type:  "RSA PRIVATE KEY",
		Bytes: x509.MarshalPKCS1PrivateKey(key),
	}))
}

func stripSpace(s string) string {
	return strings.NewReplacer(" ", "", "\n", "", "\r", "", "\t", "").Replace(s)
}
