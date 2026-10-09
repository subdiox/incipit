package kindle

import "incipit/internal/sendtokindle"

// Region is a marketplace offered at link time, as the account page needs it.
// It is the display-facing projection of a sendtokindle.Marketplace; the
// protocol detail lives in that package.
type Region struct {
	Code  string `json:"code"`
	Label string `json:"label"`
}

// Regions are the marketplaces offered, in display order.
var Regions = buildRegions()

func buildRegions() []Region {
	out := make([]Region, 0, len(sendtokindle.Marketplaces))
	for _, m := range sendtokindle.Marketplaces {
		out = append(out, Region{Code: m.Code, Label: m.Label})
	}
	return out
}

// DefaultRegion is the marketplace offered first. A Japanese account exists
// only in the jp realm and has to pick it; flip this to "jp" to default a
// Japanese deployment there.
const DefaultRegion = "global"

// region resolves a marketplace code to its definition, defaulting to
// DefaultRegion for the empty string.
func region(code string) (*sendtokindle.Marketplace, error) {
	if code == "" {
		code = DefaultRegion
	}
	return sendtokindle.Lookup(code)
}
