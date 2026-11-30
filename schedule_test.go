package main

import (
	"testing"
	"time"
)

func TestBrightnessAtClockPoints(t *testing.T) {
	s := schedule{
		pct(10).at("04:00"),
		pct(40).at("10:00"),
		pct(0).at("22:00"),
	}
	tests := []struct {
		hour, minute, want int
	}{
		{4, 0, 10},
		{7, 0, 25},
		{10, 0, 40},
		{16, 0, 20},
		{22, 0, 0},
		{23, 0, 1},
		{0, 0, 3},
		{3, 30, 9},
	}
	for _, tt := range tests {
		got, err := s.brightnessAt(aalborg, time.Date(2026, 3, 1, tt.hour, tt.minute, 0, 0, copenhagen(t)))
		if err != nil {
			t.Fatal(err)
		}
		if got != tt.want {
			t.Errorf("brightnessAt %02d:%02d = %d, want %d", tt.hour, tt.minute, got, tt.want)
		}
	}
}

func TestBrightnessAtWithOnePointIsConstant(t *testing.T) {
	s := schedule{pct(30).at(solarNoon)}
	for hour := range 24 {
		got, err := s.brightnessAt(aalborg, time.Date(2026, 3, 1, hour, 0, 0, 0, copenhagen(t)))
		if err != nil {
			t.Fatal(err)
		}
		if got != 30 {
			t.Errorf("brightnessAt %02d:00 = %d, want 30", hour, got)
		}
	}
}

func TestAnchors(t *testing.T) {
	sun := sunTimes{sunrise: 5 * time.Hour, sunset: 22 * time.Hour}
	tests := map[string]struct {
		a    anchor
		want time.Duration
	}{
		"clock":              {clock("07:30"), 7*time.Hour + 30*time.Minute},
		"plus":               {sunrise.plus(time.Hour), 6 * time.Hour},
		"minus":              {sunset.minus(90 * time.Minute), 20*time.Hour + 30*time.Minute},
		"notBefore holds":    {sunrise.notBefore("07:30"), 7*time.Hour + 30*time.Minute},
		"notBefore passes":   {sunrise.notBefore("04:00"), 5 * time.Hour},
		"notAfter holds":     {sunset.notAfter("20:30"), 20*time.Hour + 30*time.Minute},
		"notAfter passes":    {sunset.notAfter("23:00"), 22 * time.Hour},
		"between holds":      {sunset.between("18:00", "20:30"), 20*time.Hour + 30*time.Minute},
		"between passes":     {sunrise.between("04:00", "06:00"), 5 * time.Hour},
		"offset then bounds": {sunrise.plus(time.Hour).notBefore("07:30"), 7*time.Hour + 30*time.Minute},
	}
	for name, tt := range tests {
		if got := tt.a(sun); got != tt.want {
			t.Errorf("%s: got %s, want %s", name, got, tt.want)
		}
	}
}

func TestPointAtAClockTime(t *testing.T) {
	p := pct(3).at("22:00")
	if got := p.at(sunTimes{}); got != 22*time.Hour {
		t.Errorf("got %s, want 22h", got)
	}
}

func TestLevels(t *testing.T) {
	tests := []struct {
		l      level
		season float64
		want   float64
	}{
		{pct(20), 0, 20},
		{pct(20), 1, 20},
		{pct(25, 35), 0, 25},
		{pct(25, 35), 0.5, 30},
		{pct(25, 35), 1, 35},
	}
	for _, tt := range tests {
		if got := tt.l.forSeason(tt.season); got != tt.want {
			t.Errorf("%v.forSeason(%v) = %v, want %v", tt.l, tt.season, got, tt.want)
		}
	}
}

func TestMalformedPointsPanic(t *testing.T) {
	for name, build := range map[string]func(){
		"clock not HH:MM":  func() { clock("7:3o") },
		"bound not HH:MM":  func() { sunset.notAfter("19") },
		"between reversed": func() { sunset.between("20:30", "18:00") },
		"three percents":   func() { pct(1, 2, 3) },
		"at a number":      func() { pct(3).at(22) },
	} {
		func() {
			defer func() {
				if recover() == nil {
					t.Errorf("%s: no panic", name)
				}
			}()
			build()
		}()
	}
}

func TestResolveWrapsPointsAroundMidnight(t *testing.T) {
	s := schedule{pct(5).at(clock("22:00").plus(3 * time.Hour)), pct(5).at(clock("01:00").minus(2 * time.Hour))}
	points, err := s.resolve(aalborg, time.Date(2026, 3, 1, 0, 0, 0, 0, copenhagen(t)))
	if err != nil {
		t.Fatal(err)
	}
	if points[0].at != time.Hour || points[1].at != 23*time.Hour {
		t.Errorf("got %s", formatPoints(points))
	}
}

func TestValidateAcceptsSchedules(t *testing.T) {
	from := time.Date(2026, 1, 1, 0, 0, 0, 0, copenhagen(t))
	for uuid, s := range schedules {
		if err := s.validate(homeLocation, from); err != nil {
			t.Errorf("%s: %s", uuid, err)
		}
	}
}

func TestValidateRejects(t *testing.T) {
	from := time.Date(2026, 1, 1, 0, 0, 0, 0, copenhagen(t))
	tromso := location{lat: 69.65, lon: 18.96}
	tests := map[string]struct {
		s   schedule
		loc location
	}{
		"empty":                  {schedule{}, aalborg},
		"negative percent":       {schedule{pct(-1).at("05:00")}, aalborg},
		"over 100 percent":       {schedule{pct(20, 101).at("05:00")}, aalborg},
		"out of order in winter": {schedule{pct(20).at("19:00"), pct(10).at(sunset), pct(3).at("23:00")}, aalborg},
		"no sunset in summer":    {schedule{pct(10).at(sunset)}, tromso},
	}
	for name, tt := range tests {
		if tt.s.validate(tt.loc, from) == nil {
			t.Errorf("%s: no error", name)
		}
	}
}
