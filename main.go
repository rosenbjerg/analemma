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
		{dawn.notBefore(clock(6, 0)), fixed(3)},
		{sunrise.plus(time.Hour).notBefore(clock(7, 30)), fixed(20)},
		{solarNoon, seasonal(25, 35)},
		{sunset.minus(time.Hour).notAfter(clock(19, 0)), fixed(25)},
		{sunset.notBefore(clock(18, 0)).notAfter(clock(20, 30)), fixed(10)},
		{clock(22, 0), fixed(3)},
	},
}

func adjustBrightness() {
	var wg sync.WaitGroup
	for uuid, s := range schedules {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if err := fadeToSchedule(uuid, s); err != nil {
				log.Printf("%s: error adjusting brightness: %s", uuid, err)
			}
		}()
	}
	wg.Wait()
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

	job := cron.NewChain(cron.SkipIfStillRunning(cron.DefaultLogger)).Then(cron.FuncJob(adjustBrightness))
	c := cron.New()
	if _, err := c.AddJob("3 * * * *", job); err != nil {
		log.Fatalf("Error scheduling cron job: %s", err)
	}
	c.Start()

	job.Run()

	select {}
}
