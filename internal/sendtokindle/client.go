package sendtokindle

import (
	"bytes"
	"context"
	"crypto/rsa"
	"encoding/json"
	"fmt"
	"hash/crc32"
	"io"
	"net/http"
	"os"
	"strings"
	"time"
)

// credential is the serialised form of a registered device. It is a secret.
type credential struct {
	Version     int    `json:"version"`
	Marketplace string `json:"marketplace"`
	PrivateKey  string `json:"device_private_key"`
	ADPToken    string `json:"adp_token"`
	Serial      string `json:"device_serial_number"`
	DeviceName  string `json:"device_name"`
	AccountName string `json:"account_name,omitempty"`
	HomeRegion  string `json:"home_region,omitempty"`
}

// Client delivers documents to the Kindle devices of one Amazon account. It
// holds the Device Credential (ADP token plus RSA key) and the Marketplace it
// was registered in.
type Client struct {
	cred credential
	key  *rsa.PrivateKey
	http *http.Client
}

// OwnedDevice is a Kindle device or reading app registered to the account.
type OwnedDevice struct {
	Name         string          `json:"deviceName"`
	Serial       string          `json:"deviceSerialNumber"`
	Capabilities map[string]bool `json:"deviceCapabilities"`
}

// Document is one file to deliver.
type Document struct {
	// Content is read exactly once; Size bytes must be available (the upload is
	// streamed with an explicit Content-Length).
	Content io.Reader
	Size    int64

	Title  string
	Author string
	Format string // input format, e.g. "EPUB"

	// OutputFormat is the format Amazon converts to; "" means YJ (KFX), what
	// the app sends for everything but PDF.
	OutputFormat string

	// NoArchive delivers without keeping a copy in the account's cloud library.
	NoArchive bool

	// Targets are device serials to deliver to; empty means every device.
	Targets []string
}

// APIError is a non-200 response from Amazon.
type APIError struct {
	Status int
	Host   string
	Path   string
	Body   string
}

func (e *APIError) Error() string {
	return fmt.Sprintf("sendtokindle: HTTP %d from %s%s: %s", e.Status, e.Host, e.Path, e.Body)
}

// options carries the installation identity chosen at registration.
type options struct {
	deviceName string
	osVer      string
	http       *http.Client
}

// An Option customises registration.
type Option func(*options)

// WithDeviceName sets the device_model reported to Amazon. Note Amazon derives
// the name it shows in Manage Your Content & Devices from the application, not
// this value.
func WithDeviceName(name string) Option { return func(o *options) { o.deviceName = name } }

// WithOSVersion overrides the reported OS string (default: the marketplace's).
func WithOSVersion(v string) Option { return func(o *options) { o.osVer = v } }

// WithHTTPClient sets the HTTP client used for every request.
func WithHTTPClient(c *http.Client) Option { return func(o *options) { o.http = c } }

func newOptions(opts []Option) *options {
	o := &options{http: http.DefaultClient}
	for _, f := range opts {
		f(o)
	}
	if o.deviceName == "" {
		if h, err := os.Hostname(); err == nil && h != "" {
			o.deviceName = h
		} else {
			o.deviceName = "sendtokindle"
		}
	}
	return o
}

func (o *options) osVersion() string {
	if o.osVer != "" {
		return o.osVer
	}
	return defaultOS
}

func newClient(cred credential, h *http.Client) (*Client, error) {
	if _, err := Lookup(cred.Marketplace); err != nil {
		return nil, err
	}
	key, err := parsePrivateKey(cred.PrivateKey)
	if err != nil {
		return nil, err
	}
	if h == nil {
		h = http.DefaultClient
	}
	return &Client{cred: cred, key: key, http: h}, nil
}

// Load reads a Device Credential previously written by Marshal.
func Load(r io.Reader) (*Client, error) {
	var c credential
	if err := json.NewDecoder(r).Decode(&c); err != nil {
		return nil, fmt.Errorf("sendtokindle: decoding credential: %w", err)
	}
	if c.Version != 1 {
		return nil, fmt.Errorf("sendtokindle: unsupported credential version %d", c.Version)
	}
	return newClient(c, http.DefaultClient)
}

// Marshal writes the Device Credential as JSON. It is a secret: store it
// accordingly (incipit seals it with AES-256-GCM).
func (c *Client) Marshal(w io.Writer) error {
	e := json.NewEncoder(w)
	e.SetIndent("", "  ")
	if err := e.Encode(c.cred); err != nil {
		return fmt.Errorf("sendtokindle: encoding credential: %w", err)
	}
	return nil
}

// SetHTTPClient sets the HTTP client used for subsequent requests.
func (c *Client) SetHTTPClient(h *http.Client) {
	if h != nil {
		c.http = h
	}
}

// Serial, AccountName, HomeRegion and MarketplaceCode report non-secret facts.
func (c *Client) Serial() string          { return c.cred.Serial }
func (c *Client) AccountName() string     { return c.cred.AccountName }
func (c *Client) HomeRegion() string      { return c.cred.HomeRegion }
func (c *Client) MarketplaceCode() string { return c.cred.Marketplace }

// Devices lists the Kindle devices and reading apps registered to the account.
func (c *Client) Devices(ctx context.Context) ([]OwnedDevice, error) {
	var out struct {
		Owned []OwnedDevice `json:"ownedDevices"`
	}
	body := c.encode(map[string]any{"clientInfo": c.clientInfo()})
	if err := c.signedPost(ctx, "/import/kindle-doc/get-device-list", body, &out); err != nil {
		return nil, err
	}
	return out.Owned, nil
}

// Send delivers one document. Delivery is three steps — request an upload URL,
// stream the bytes, then ask Amazon to convert and deliver — and a failure
// part-way leaves no document.
func (c *Client) Send(ctx context.Context, doc Document) error {
	if doc.Size <= 0 {
		return fmt.Errorf("sendtokindle: document size must be positive, got %d", doc.Size)
	}
	if doc.Format == "" {
		return fmt.Errorf("sendtokindle: document format is required")
	}
	outFormat := doc.OutputFormat
	if outFormat == "" {
		// MOBI is for web pages only: Amazon accepts an EPUB sent with it, then
		// never delivers.
		outFormat = "YJ"
	}

	targets := doc.Targets
	if len(targets) == 0 {
		owned, err := c.Devices(ctx)
		if err != nil {
			return err
		}
		for _, d := range owned {
			targets = append(targets, d.Serial)
		}
		if len(targets) == 0 {
			return fmt.Errorf("sendtokindle: account has no devices to deliver to")
		}
	}

	// The app sends the file's real CRC32; compute it before the upload
	// consumes the reader.
	sum, err := checksum(doc)
	if err != nil {
		return err
	}

	var up struct {
		StatusCode int    `json:"statusCode"`
		STKToken   string `json:"stkToken"`
		UploadURL  string `json:"uploadUrl"`
	}
	body := c.encode(map[string]any{"clientInfo": c.clientInfo(), "fileSize": doc.Size})
	if err := c.signedPost(ctx, "/import/upload-url", body, &up); err != nil {
		return err
	}
	if up.StatusCode != 0 {
		return fmt.Errorf("sendtokindle: upload-url returned statusCode %d", up.StatusCode)
	}
	if up.UploadURL == "" || up.STKToken == "" {
		return fmt.Errorf("sendtokindle: upload-url returned no URL")
	}
	if err := c.upload(ctx, up.UploadURL, doc); err != nil {
		return err
	}

	var res struct {
		StatusCode int `json:"statusCode"`
	}
	body = c.encode(map[string]any{
		"clientInfo":    c.clientInfo(),
		"stkToken":      up.STKToken,
		"targetDevices": targets,
		"documentMetadata": map[string]any{
			"title": doc.Title, "author": doc.Author,
			// The app sends the file extension as-is ("epub").
			"inputFormat": strings.ToLower(doc.Format), "outputFormat": outFormat, "crc32": sum,
		},
		"deliveryMechanism":       "WIFI",
		"archive":                 !doc.NoArchive,
		"sendTimeMillis":          nowMillis(),
		"shouldExtractWebContent": false,
		"forceConvert":            false,
	})
	if err := c.signedPost(ctx, "/import/kindle-doc/send-to-kindle", body, &res); err != nil {
		return err
	}
	// HTTP 200 alone is not acceptance: the app treats only statusCode 0 as
	// success.
	if res.StatusCode != 0 {
		return fmt.Errorf("sendtokindle: send-to-kindle returned statusCode %d", res.StatusCode)
	}
	return nil
}

// checksum returns the CRC32 of the document's content and rewinds it. A
// reader that cannot seek is streamed once, so it gets 0, which Amazon also
// accepts.
func checksum(doc Document) (uint32, error) {
	rs, ok := doc.Content.(io.ReadSeeker)
	if !ok {
		return 0, nil
	}
	start, err := rs.Seek(0, io.SeekCurrent)
	if err != nil {
		return 0, err
	}
	h := crc32.NewIEEE()
	if _, err := io.CopyN(h, rs, doc.Size); err != nil {
		return 0, fmt.Errorf("sendtokindle: reading document for checksum: %w", err)
	}
	if _, err := rs.Seek(start, io.SeekStart); err != nil {
		return 0, err
	}
	return h.Sum32(), nil
}

// Deregister removes this device from the account, invalidating the credential.
// Content already delivered is left in place.
func (c *Client) Deregister(ctx context.Context) error {
	const path = "/FirsProxy/disownFiona?contentDeleted=false"
	dg, err := digest(c.key, c.cred.ADPToken, http.MethodGet, path, "")
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://"+firsHost+path, nil)
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "text/xml")
	req.Header.Set("Accept-Language", "en-US,*")
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.Header.Set("X-ADP-Request-Digest", dg)
	req.Header.Set("X-ADP-Authentication-Token", c.cred.ADPToken)
	_, err = send(c.http, req)
	return err
}

// clientInfo is the installation descriptor every delivery call carries.
func (c *Client) clientInfo() map[string]string {
	return map[string]string{
		"appName": deliveryAppName, "appVersion": appVersion,
		"os": defaultOS, "osArchitecture": osArch,
	}
}

// encode marshals a delivery body. The exact bytes matter only in that the
// signature must cover what is actually sent, so we marshal once and both sign
// and send the same slice.
func (c *Client) encode(body map[string]any) []byte {
	b, _ := json.Marshal(body)
	return b
}

// signedPost posts an ADP-signed JSON request to the delivery host.
func (c *Client) signedPost(ctx context.Context, path string, body []byte, out any) error {
	dg, err := digest(c.key, c.cred.ADPToken, http.MethodPost, path, string(body))
	if err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		"https://"+deliveryHost+path, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept-Language", "en-US,*")
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.Header.Set("X-ADP-Request-Digest", dg)
	req.Header.Set("X-ADP-Authentication-Token", c.cred.ADPToken)

	b, err := send(c.http, req)
	if err != nil {
		return err
	}
	if out == nil {
		return nil
	}
	if err := json.Unmarshal(b, out); err != nil {
		return fmt.Errorf("sendtokindle: decoding %s response: %w", path, err)
	}
	return nil
}

// upload streams the document bytes to the presigned URL. The PUT is not ADP
// signed — the URL carries its own authorisation.
func (c *Client) upload(ctx context.Context, url string, doc Document) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodPut, url, doc.Content)
	if err != nil {
		return err
	}
	req.ContentLength = doc.Size
	req.Header.Set("User-Agent", "Mozilla/5.0")
	req.Header.Set("Accept-Language", "en-US,*")
	if _, err := send(c.http, req); err != nil {
		return fmt.Errorf("sendtokindle: uploading document: %w", err)
	}
	return nil
}

func nowMillis() int64 { return time.Now().UnixMilli() }

func send(h *http.Client, req *http.Request) ([]byte, error) {
	if h == nil {
		h = http.DefaultClient
	}
	res, err := h.Do(req)
	if err != nil {
		return nil, fmt.Errorf("sendtokindle: %s %s: %w", req.Method, req.URL.Host, err)
	}
	defer res.Body.Close()

	b, err := io.ReadAll(res.Body)
	if err != nil {
		return nil, fmt.Errorf("sendtokindle: reading response: %w", err)
	}
	if res.StatusCode != http.StatusOK {
		return nil, &APIError{
			Status: res.StatusCode, Host: req.URL.Host,
			Path: req.URL.Path, Body: truncate(b),
		}
	}
	return b, nil
}

func truncate(b []byte) string {
	s := strings.TrimSpace(string(b))
	if len(s) > 500 {
		s = s[:500] + "…"
	}
	return s
}
