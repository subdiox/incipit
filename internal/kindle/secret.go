package kindle

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"errors"
	"fmt"
	"io"
)

// ErrNoKey is returned when the server has no encryption key, which makes
// storing a device credential impossible.
var ErrNoKey = errors.New("kindle: no encryption key configured")

// encrypt seals plaintext with AES-256-GCM, returning nonce||ciphertext. The
// credential this protects can push documents to someone's Kindles, so it is
// never written to app.db in the clear.
func encrypt(key, plaintext []byte) ([]byte, error) {
	gcm, err := newGCM(key)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, err
	}
	return gcm.Seal(nonce, nonce, plaintext, nil), nil
}

// decrypt opens a value produced by encrypt.
func decrypt(key, sealed []byte) ([]byte, error) {
	gcm, err := newGCM(key)
	if err != nil {
		return nil, err
	}
	if len(sealed) < gcm.NonceSize() {
		return nil, errors.New("kindle: credential is truncated")
	}
	nonce, body := sealed[:gcm.NonceSize()], sealed[gcm.NonceSize():]
	out, err := gcm.Open(nil, nonce, body, nil)
	if err != nil {
		// Either the stored bytes are corrupt or kindle.key was replaced; both
		// mean the user has to link again, so say so rather than leak detail.
		return nil, errors.New("kindle: stored credential could not be decrypted (re-link required)")
	}
	return out, nil
}

func newGCM(key []byte) (cipher.AEAD, error) {
	if len(key) != 32 {
		return nil, ErrNoKey
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, fmt.Errorf("kindle: cipher: %w", err)
	}
	return cipher.NewGCM(block)
}
