package main

import (
	"fmt"
	"math"
	"time"
)

func getTargetBrightness(interpolator func(hour int, minute int) int) int {
	now := time.Now()
	return interpolator(now.Hour(), now.Minute())
}

func smooth(uuid string, interpolator func(hour int, minute int) int) error {
	display, err := openDDCDisplay(uuid)
	if err != nil {
		return err
	}
	defer display.Close()

	reached, err := adjust(uuid, display, interpolator)
	if reached || err != nil {
		return err
	}

	ticker := time.NewTicker(time.Minute)
	defer ticker.Stop()

	for range ticker.C {
		reached, err = adjust(uuid, display, interpolator)
		if reached || err != nil {
			return err
		}
	}

	return nil
}

func adjust(uuid string, display *ddcDisplay, interpolator func(hour int, minute int) int) (bool, error) {
	current, maximum, err := display.getVCP(vcpLuminance)
	if err != nil {
		return false, err
	}
	target := percentOf(getTargetBrightness(interpolator), maximum)
	fmt.Printf("%s: target=%d - current=%d (of %d)\n", uuid, target, current, maximum)
	if current == target {
		fmt.Printf("%s: reached target\n", uuid)
		return true, nil
	}

	next := stepToward(current, target, maximum)
	if err := display.setVCP(vcpLuminance, next); err != nil {
		return false, err
	}

	fmt.Printf("%s: brightness changed to %d (of %d)\n", uuid, next, maximum)
	return false, nil
}

func percentOf(pct int, maximum uint16) uint16 {
	return uint16(math.Round(float64(pct) * float64(maximum) / 100))
}

func stepToward(current, target, maximum uint16) uint16 {
	step := max(1, percentOf(1, maximum))
	if current < target {
		return min(current+step, target)
	}
	return max(current-min(step, current), target)
}
