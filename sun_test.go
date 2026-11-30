package main

import (
	"math"
	"testing"
	"time"
)

var aalborg = location{lat: 57.05, lon: 9.92}

func copenhagen(t *testing.T) *time.Location {
	t.Helper()
	loc, err := time.LoadLocation("Europe/Copenhagen")
	if err != nil {
		t.Fatal(err)
	}
	return loc
}

func TestSunTimesInAalborg(t *testing.T) {
	hm := func(h, m int) time.Duration { return time.Duration(h)*time.Hour + time.Duration(m)*time.Minute }
	tests := []struct {
		month time.Month
		want  sunTimes
	}{
		{time.January, sunTimes{dawn: hm(8, 2), sunrise: hm(8, 48), solarNoon: hm(12, 30), sunset: hm(16, 13), dusk: hm(16, 59)}},
		{time.July, sunTimes{dawn: hm(3, 48), sunrise: hm(4, 48), solarNoon: hm(13, 26), sunset: hm(22, 4), dusk: hm(23, 4)}},
	}
	for _, tt := range tests {
		got, err := sunTimesOn(aalborg, time.Date(2026, tt.month, 15, 0, 0, 0, 0, copenhagen(t)))
		if err != nil {
			t.Fatal(err)
		}
		for name, pair := range map[string][2]time.Duration{
			"dawn":      {got.dawn, tt.want.dawn},
			"sunrise":   {got.sunrise, tt.want.sunrise},
			"solarNoon": {got.solarNoon, tt.want.solarNoon},
			"sunset":    {got.sunset, tt.want.sunset},
			"dusk":      {got.dusk, tt.want.dusk},
		} {
			if diff := pair[0] - pair[1]; diff < -2*time.Minute || diff > 2*time.Minute {
				t.Errorf("15 %s %s = %s, want %s ± 2m", tt.month, name, pair[0], pair[1])
			}
		}
	}
}

func TestSeasonFollowsTheSolstices(t *testing.T) {
	for _, tt := range []struct {
		month time.Month
		want  float64
	}{{time.December, 0}, {time.March, 0.5}, {time.June, 1}} {
		got, err := sunTimesOn(aalborg, time.Date(2026, tt.month, 21, 0, 0, 0, 0, copenhagen(t)))
		if err != nil {
			t.Fatal(err)
		}
		if math.Abs(got.season-tt.want) > 0.03 {
			t.Errorf("21 %s season = %.3f, want %.1f", tt.month, got.season, tt.want)
		}
	}
}

func TestSunTimesFailWithoutSunset(t *testing.T) {
	if _, err := sunTimesOn(location{lat: 69.65, lon: 18.96}, time.Date(2026, 6, 21, 0, 0, 0, 0, time.UTC)); err == nil {
		t.Error("no error at midsummer in Tromsø")
	}
}
