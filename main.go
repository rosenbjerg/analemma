package main

import (
	"log"
	"sync"
	"time"

	"github.com/robfig/cron/v3"
)

const homeMonitorUUID = "830CE6CB-A5F4-4640-B60B-9E712AB3739F"

var homeLocation = location{lat: 57.05, lon: 9.92}

var schedules = map[string]schedule{
	homeMonitorUUID: {
		pct(3).at(dawn.notBefore("06:00")),
		pct(20).at(sunrise.plus(time.Hour).notBefore("07:30")),
		pct(25, 35).at(solarNoon),
		pct(25).at(sunset.minus(time.Hour).notAfter("19:00")),
		pct(10).at(sunset.between("18:00", "20:30")),
		pct(3).at("22:00"),
	},
}

var adjusting sync.Mutex

func adjustBrightness(jump bool) {
	if !adjusting.TryLock() {
		log.Println("Skipping run: the previous one is still adjusting")
		return
	}
	defer adjusting.Unlock()

	var wg sync.WaitGroup
	for uuid, s := range schedules {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if err := fadeToSchedule(uuid, s, jump); err != nil {
				log.Printf("%s: error adjusting brightness: %s", uuid, err)
			}
		}()
	}
	wg.Wait()
}

func adjustAfterWaking() {
	ticker := time.NewTicker(time.Minute)
	for last := time.Now(); ; last = time.Now() {
		<-ticker.C
		if sleptSince(last) {
			log.Println("Woke from sleep")
			adjustBrightness(true)
		}
	}
}

func main() {
	log.Println("Automatic monitor brightness controller starting")
	now := time.Now()
	for uuid, s := range schedules {
		if err := s.validate(homeLocation, now); err != nil {
			log.Fatalf("Schedule for %s: %s", uuid, err)
		}
		points, err := s.resolve(homeLocation, now)
		if err != nil {
			log.Fatalf("Schedule for %s: %s", uuid, err)
		}
		log.Printf("Schedule for %s today: %s", uuid, formatPoints(points))
	}

	c := cron.New()
	if _, err := c.AddFunc("3 * * * *", func() { adjustBrightness(false) }); err != nil {
		log.Fatalf("Error scheduling cron job: %s", err)
	}
	c.Start()
	go adjustAfterWaking()

	adjustBrightness(true)

	select {}
}
