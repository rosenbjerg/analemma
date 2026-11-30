package main

import (
	"errors"
	"fmt"
	"maps"
	"slices"
)

type schedule map[int]int

func (s schedule) validate() error {
	if len(s) == 0 {
		return errors.New("schedule has no points")
	}
	for hour, pct := range s {
		if hour < 0 || hour > 23 {
			return fmt.Errorf("hour %d is not between 0 and 23", hour)
		}
		if pct < 0 || pct > 100 {
			return fmt.Errorf("brightness %d%% at hour %d is not between 0 and 100", pct, hour)
		}
	}
	return nil
}

func (s schedule) brightnessAt(hour, minute int) int {
	hours := slices.Sorted(maps.Keys(s))
	start, end := hours[len(hours)-1], hours[0]
	for i := range len(hours) - 1 {
		if hour >= hours[i] && hour < hours[i+1] {
			start, end = hours[i], hours[i+1]
			break
		}
	}

	spanHours := end - start
	if spanHours <= 0 {
		spanHours += 24
	}
	elapsedMinutes := (hour*60 + minute - start*60 + 24*60) % (24 * 60)
	ratio := float64(elapsedMinutes) / float64(spanHours*60)
	return int(float64(s[start]) + float64(s[end]-s[start])*ratio)
}
