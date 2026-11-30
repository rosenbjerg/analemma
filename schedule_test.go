package main

import (
	"testing"
	"time"
)

func TestBrightnessAtClockPoints(t *testing.T) {
	s := schedule{
		{clock(4, 0), fixed(10)},
		{clock(10, 0), fixed(40)},
		{clock(22, 0), fixed(0)},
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
	s := schedule{{solarNoon, fixed(30)}}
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
		"plus":               {sunrise.plus(time.Hour), 6 * time.Hour},
		"minus":              {sunset.minus(90 * time.Minute), 20*time.Hour + 30*time.Minute},
		"notBefore holds":    {sunrise.notBefore(clock(7, 30)), 7*time.Hour + 30*time.Minute},
		"notBefore passes":   {sunrise.notBefore(clock(4, 0)), 5 * time.Hour},
		"notAfter holds":     {sunset.notAfter(clock(20, 30)), 20*time.Hour + 30*time.Minute},
		"notAfter passes":    {sunset.notAfter(clock(23, 0)), 22 * time.Hour},
		"clamped":            {sunset.notBefore(clock(18, 0)).notAfter(clock(20, 30)), 20*time.Hour + 30*time.Minute},
		"offset then bounds": {sunrise.plus(time.Hour).notBefore(clock(7, 30)), 7*time.Hour + 30*time.Minute},
	}
	for name, tt := range tests {
		if got := tt.a(sun); got != tt.want {
			t.Errorf("%s: got %s, want %s", name, got, tt.want)
		}
	}
}

func TestSeasonalLevel(t *testing.T) {
	l := seasonal(25, 35)
	for season, want := range map[float64]float64{0: 25, 0.5: 30, 1: 35} {
		if got := l.at(season); got != want {
			t.Errorf("at(%v) = %v, want %v", season, got, want)
		}
	}
}

func TestResolveWrapsPointsAroundMidnight(t *testing.T) {
	s := schedule{{clock(22, 0).plus(3 * time.Hour), fixed(5)}, {clock(1, 0).minus(2 * time.Hour), fixed(5)}}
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
		"negative percent":       {schedule{{clock(5, 0), fixed(-1)}}, aalborg},
		"over 100 percent":       {schedule{{clock(5, 0), seasonal(20, 101)}}, aalborg},
		"out of order in winter": {schedule{{clock(19, 0), fixed(20)}, {sunset, fixed(10)}, {clock(23, 0), fixed(3)}}, aalborg},
		"no sunset in summer":    {schedule{{sunset, fixed(10)}}, tromso},
	}
	for name, tt := range tests {
		if tt.s.validate(tt.loc, from) == nil {
			t.Errorf("%s: no error", name)
		}
	}
}
