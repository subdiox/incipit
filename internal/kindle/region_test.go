package kindle

import "testing"

func TestRegionResolution(t *testing.T) {
	for _, tc := range []struct {
		code string
		want string
	}{
		{"", "global"}, // empty resolves to the default, not the deployment's country
		{"global", "global"},
		{"jp", "jp"},
	} {
		m, err := region(tc.code)
		if err != nil {
			t.Fatalf("region(%q): %v", tc.code, err)
		}
		if m.Code != tc.want {
			t.Errorf("region(%q).Code = %q, want %q", tc.code, m.Code, tc.want)
		}
	}
	if _, err := region("us-east-1"); err == nil {
		t.Fatal("expected an error for an unknown region")
	}
}

func TestRegionsExposedToAPI(t *testing.T) {
	if len(Regions) < 2 {
		t.Fatalf("want at least global and jp, got %d", len(Regions))
	}
	seen := map[string]string{}
	for _, r := range Regions {
		if r.Code == "" || r.Label == "" {
			t.Errorf("region has empty code or label: %+v", r)
		}
		seen[r.Code] = r.Label
	}
	for _, code := range []string{"global", "jp"} {
		if _, ok := seen[code]; !ok {
			t.Errorf("region %q not offered", code)
		}
	}
}
