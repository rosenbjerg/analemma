package main

import (
	"fmt"
	"log"
	"sort"
	"sync"

	"github.com/robfig/cron/v3"
)

const homeMonitorUuid = "830CE6CB-A5F4-4640-B60B-9E712AB3739F"

var schedules = map[string]map[int]int{
	homeMonitorUuid: {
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
	for uuid, schedule := range schedules {
		interpolator := createInterpolator(schedule)
		wg.Add(1)
		go func() {
			defer wg.Done()
			if err := smooth(uuid, interpolator); err != nil {
				log.Printf("%s: error adjusting brightness: %s\n", uuid, err)
			}
		}()
	}
	wg.Wait()
}

func createInterpolator(data map[int]int) func(hour, minute int) int {
	// Extract and sort time keys.
	times := make([]int, 0, len(data))
	for t := range data {
		times = append(times, t)
	}
	sort.Ints(times)

	return func(hour, minute int) int {
		var start, end int
		for i := 0; i < len(times)-1; i++ {
			if hour >= times[i] && hour < times[i+1] {
				start, end = times[i], times[i+1]
				goto calc
			}
		}
		// Loop around at midnight.
		start, end = times[len(times)-1], times[0]
	calc:
		var totalMinutes int
		if end > start {
			totalMinutes = (end - start) * 60
		} else {
			totalMinutes = (24 - start + end) * 60
		}
		currentMinutes := (hour*60 + minute) - (start * 60)
		if currentMinutes < 0 {
			currentMinutes += 24 * 60
		}
		ratio := float64(currentMinutes) / float64(totalMinutes)
		b1 := data[start]
		b2 := data[end]
		return int(float64(b1) + (float64(b2)-float64(b1))*ratio)
	}
}

func main() {
	fmt.Printf("Automatic monitor brightness controller starting..\n\n")
	for uuid, schedule := range schedules {
		interpolator := createInterpolator(schedule)
		fmt.Printf("Schedule for %s:\n", uuid)
		for i := 0; i < 24; i++ {
			fmt.Printf("%d: %.2f\n", i, float64(interpolator(i, 0))/100)
		}
		fmt.Println()
	}

	job := cron.NewChain(cron.SkipIfStillRunning(cron.DefaultLogger)).Then(cron.FuncJob(adjustBrightness))
	c := cron.New()
	if _, err := c.AddJob("3 * * * *", job); err != nil {
		log.Fatalf("Error scheduling cron job: %s\n", err)
	}
	c.Start()

	job.Run()

	select {}
}
