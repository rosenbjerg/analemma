package main

import (
	"cmp"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"
)

const day = 24 * time.Hour

type anchor func(sunTimes) time.Duration

var (
	dawn      anchor = func(s sunTimes) time.Duration { return s.dawn }
	sunrise   anchor = func(s sunTimes) time.Duration { return s.sunrise }
	solarNoon anchor = func(s sunTimes) time.Duration { return s.solarNoon }
	sunset    anchor = func(s sunTimes) time.Duration { return s.sunset }
	dusk      anchor = func(s sunTimes) time.Duration { return s.dusk }
)

func clock(hhmm string) anchor {
	at := parseClock(hhmm)
	return func(sunTimes) time.Duration { return at }
}

func parseClock(hhmm string) time.Duration {
	t, err := time.Parse("15:04", hhmm)
	if err != nil {
		panic(fmt.Sprintf("clock time %q is not HH:MM", hhmm))
	}
	return timeOfDay(t)
}

func (a anchor) plus(d time.Duration) anchor {
	return func(s sunTimes) time.Duration { return a(s) + d }
}

func (a anchor) minus(d time.Duration) anchor {
	return a.plus(-d)
}

func (a anchor) notBefore(hhmm string) anchor {
	bound := parseClock(hhmm)
	return func(s sunTimes) time.Duration { return max(a(s), bound) }
}

func (a anchor) notAfter(hhmm string) anchor {
	bound := parseClock(hhmm)
	return func(s sunTimes) time.Duration { return min(a(s), bound) }
}

func (a anchor) between(from, to string) anchor {
	if parseClock(from) > parseClock(to) {
		panic(fmt.Sprintf("between(%q, %q) ends before it starts", from, to))
	}
	return a.notBefore(from).notAfter(to)
}

type level struct {
	winter, summer int
}

func pct(p int, summer ...int) level {
	switch len(summer) {
	case 0:
		return level{p, p}
	case 1:
		return level{p, summer[0]}
	}
	panic(fmt.Sprintf("pct takes one percent or a winter and a summer percent, not %d", 1+len(summer)))
}

func (l level) at(when any) point {
	switch w := when.(type) {
	case anchor:
		return point{w, l}
	case string:
		return point{clock(w), l}
	}
	panic(fmt.Sprintf("a point is at an anchor or an HH:MM clock time, not %v", when))
}

func (l level) forSeason(season float64) float64 {
	return float64(l.winter) + float64(l.summer-l.winter)*season
}

type point struct {
	at  anchor
	pct level
}

type schedule []point

type resolvedPoint struct {
	at  time.Duration
	pct float64
}

func (s schedule) resolve(loc location, date time.Time) ([]resolvedPoint, error) {
	sun, err := sunTimesOn(loc, date)
	if err != nil {
		return nil, err
	}
	points := make([]resolvedPoint, len(s))
	for i, p := range s {
		points[i] = resolvedPoint{at: (p.at(sun)%day + day) % day, pct: p.pct.forSeason(sun.season)}
	}
	return points, nil
}

func (s schedule) validate(loc location, from time.Time) error {
	if len(s) == 0 {
		return errors.New("schedule has no points")
	}
	for i, p := range s {
		for _, pct := range []int{p.pct.winter, p.pct.summer} {
			if pct < 0 || pct > 100 {
				return fmt.Errorf("brightness %d%% of point %d is not between 0 and 100", pct, i+1)
			}
		}
	}
	for d := range 366 {
		date := from.AddDate(0, 0, d)
		points, err := s.resolve(loc, date)
		if err != nil {
			return err
		}
		if !inListedOrder(points) {
			return fmt.Errorf("on %s the points are out of their listed order: %s", date.Format(time.DateOnly), formatPoints(points))
		}
	}
	return nil
}

func inListedOrder(points []resolvedPoint) bool {
	wraps := 0
	for i, p := range points {
		if points[(i+1)%len(points)].at <= p.at {
			wraps++
		}
	}
	return wraps == 1
}

func (s schedule) brightnessAt(loc location, t time.Time) (int, error) {
	points, err := s.resolve(loc, t)
	if err != nil {
		return 0, err
	}
	slices.SortFunc(points, func(a, b resolvedPoint) int { return cmp.Compare(a.at, b.at) })

	now := timeOfDay(t)
	start, end := points[len(points)-1], points[0]
	for i := range len(points) - 1 {
		if now >= points[i].at && now < points[i+1].at {
			start, end = points[i], points[i+1]
			break
		}
	}

	span := end.at - start.at
	if span <= 0 {
		span += day
	}
	elapsed := (now - start.at + day) % day
	ratio := float64(elapsed) / float64(span)
	return int(start.pct + (end.pct-start.pct)*ratio), nil
}

func formatPoints(points []resolvedPoint) string {
	var b strings.Builder
	for _, p := range points {
		fmt.Fprintf(&b, " %02d:%02d %.0f%%", int(p.at.Hours()), int(p.at.Minutes())%60, p.pct)
	}
	return strings.TrimSpace(b.String())
}
