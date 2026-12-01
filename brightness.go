package main

import (
	"log"
	"math"
	"time"
)

const fadeStep = 30 * time.Second

func fadeToSchedule(uuid string, s schedule, jump bool) error {
	display, err := openDDCDisplay(uuid)
	if err != nil {
		return err
	}
	defer display.Close()

	ticker := time.NewTicker(fadeStep)
	defer ticker.Stop()

	for {
		lastStep := time.Now()
		reached, err := adjust(uuid, display, s, jump)
		if reached || err != nil {
			return err
		}
		<-ticker.C
		jump = sleptSince(lastStep)
	}
}

func sleptSince(t time.Time) bool {
	wallElapsed := time.Now().Round(0).Sub(t.Round(0))
	return wallElapsed-time.Since(t) > time.Minute
}

func adjust(uuid string, display *ddcDisplay, s schedule, jump bool) (bool, error) {
	current, maximum, err := display.getVCP(vcpLuminance)
	if err != nil {
		return false, err
	}
	now := time.Now()
	pct, err := s.brightnessAt(homeLocation, now)
	if err != nil {
		return false, err
	}
	target := percentOf(pct, maximum)
	log.Printf("%s: target=%d - current=%d (of %d)", uuid, target, current, maximum)
	if current == target {
		log.Printf("%s: reached target", uuid)
		return true, nil
	}

	next := stepToward(current, target, maximum)
	if jump {
		next = target
	}
	if err := display.setVCP(vcpLuminance, next); err != nil {
		return false, err
	}

	log.Printf("%s: brightness changed to %d (of %d)", uuid, next, maximum)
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
