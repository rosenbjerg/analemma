package main

import (
	"fmt"
	"testing"
)

func TestParseBrightnessRoundTripsEverySetValue(t *testing.T) {
	for pct := 0; pct <= 100; pct++ {
		got, err := parseBrightness(fmt.Sprintf("%.2f\n", float64(pct)/100))
		if err != nil {
			t.Fatal(err)
		}
		if got != pct {
			t.Errorf("set %d%%, read back %d%%", pct, got)
		}
	}
}
