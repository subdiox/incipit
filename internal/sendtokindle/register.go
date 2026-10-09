package sendtokindle

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
)

func newSerial() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", fmt.Errorf("sendtokindle: generating serial: %w", err)
	}
	return strings.ToUpper(hex.EncodeToString(b)), nil
}

// pandaRegister mints a device credential at /auth/register. authData is what
// proves the user consented — here, an approved code pair (CodePair.Register).
func pandaRegister(ctx context.Context, m *Marketplace, o *options, serial string, authData map[string]any) (credential, error) {
	body, _ := json.Marshal(map[string]any{
		// Only the device credential. The Android app also asks for a bearer
		// token and website cookies, which reach the whole web account; we never
		// use them, so we do not have Amazon mint them.
		"requested_token_type": []string{"mac_dms"},
		"registration_data": map[string]string{
			"domain":           "Device",
			"app_version":      appVersion,
			"device_serial":    serial,
			"device_type":      deviceType,
			"device_name":      o.deviceName,
			"os_version":       o.osVersion(),
			"software_version": softwareVer,
			"device_model":     o.deviceName,
			"app_name":         appName,
		},
		"auth_data":            authData,
		"requested_extensions": []string{"device_info", "customer_info"},
	})

	req, err := http.NewRequestWithContext(ctx, http.MethodPost,
		"https://"+m.authHost+"/auth/register", bytes.NewReader(body))
	if err != nil {
		return credential{}, err
	}
	setPandaHeaders(req, m)

	b, err := send(o.http, req)
	if err != nil {
		return credential{}, err
	}
	var out struct {
		Response struct {
			Success struct {
				Tokens struct {
					MacDMS struct {
						ADPToken   string `json:"adp_token"`
						PrivateKey string `json:"device_private_key"`
					} `json:"mac_dms"`
				} `json:"tokens"`
				Extensions struct {
					DeviceInfo struct {
						DeviceName string `json:"device_name"`
					} `json:"device_info"`
					CustomerInfo struct {
						Name    string `json:"name"`
						Country string `json:"country_of_residence"`
					} `json:"customer_info"`
				} `json:"extensions"`
			} `json:"success"`
			Error struct {
				Code    string `json:"code"`
				Message string `json:"message"`
			} `json:"error"`
		} `json:"response"`
	}
	if err := json.Unmarshal(b, &out); err != nil {
		return credential{}, fmt.Errorf("sendtokindle: decoding registration response: %w", err)
	}
	if out.Response.Error.Code != "" {
		return credential{}, fmt.Errorf("sendtokindle: registration rejected: %s: %s",
			out.Response.Error.Code, out.Response.Error.Message)
	}
	succ := out.Response.Success
	deviceName := succ.Extensions.DeviceInfo.DeviceName
	if deviceName == "" {
		deviceName = o.deviceName
	}
	return buildCredential(m, serial,
		succ.Tokens.MacDMS.PrivateKey, succ.Tokens.MacDMS.ADPToken,
		deviceName, succ.Extensions.CustomerInfo.Name, succ.Extensions.CustomerInfo.Country)
}

func buildCredential(m *Marketplace, serial, privateKey, adpToken, deviceName, account, homeRegion string) (credential, error) {
	if adpToken == "" || privateKey == "" {
		return credential{}, fmt.Errorf("sendtokindle: incomplete registration response (no adp_token or device_private_key)")
	}
	key, err := parsePrivateKey(privateKey)
	if err != nil {
		return credential{}, err
	}
	return credential{
		Version:     1,
		Marketplace: m.Code,
		PrivateKey:  encodePrivateKeyPEM(key),
		ADPToken:    adpToken,
		Serial:      serial,
		DeviceName:  deviceName,
		AccountName: account,
		HomeRegion:  homeRegion,
	}, nil
}

// setPandaHeaders sets the headers the Android sign-in library sends to the
// identity service (api.amazon.*).
func setPandaHeaders(req *http.Request, m *Marketplace) {
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept-Language", m.language)
	req.Header.Set("x-amzn-identity-auth-domain", m.authHost)
	req.Header.Set("User-Agent", "Mozilla/5.0")
}
