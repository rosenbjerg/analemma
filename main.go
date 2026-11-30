package main

import (
	"fmt"
	"log"
	"strings"
	"sync"

	"github.com/robfig/cron/v3"
)

const homeMonitorUUID = "830CE6CB-A5F4-4640-B60B-9E712AB3739F"

var schedules = map[string]schedule{
	homeMonitorUUID: {
		4:  3,
		6:  20,
		10: 25,
		15: 35,
		19: 30,
		21: 10,
		22: 3,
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
	for uuid, s := range schedules {
		if err := s.validate(); err != nil {
			log.Fatalf("Schedule for %s: %s", uuid, err)
		}
		var hours strings.Builder
		for hour := range 24 {
			fmt.Fprintf(&hours, " %d:%d%%", hour, s.brightnessAt(hour, 0))
		}
		log.Printf("Schedule for %s:%s", uuid, hours.String())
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
