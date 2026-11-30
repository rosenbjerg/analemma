package main

import (
	"fmt"
	"io"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"
)

const durationMinutes = 15

const homeMonitorUuid = "830CE6CB-A5F4-4640-B60B-9E712AB3739F"

var httpClient = &http.Client{Timeout: 10 * time.Second}

func request(query string) (string, error) {
	resp, err := httpClient.Get(fmt.Sprintf("http://localhost:55777/%s", query))
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", err
	}
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("%s: %s", resp.Status, strings.TrimSpace(string(body)))
	}
	return string(body), nil
}

func setBrightness(brightnessPct int) error {
	_, err := request(fmt.Sprintf("set?UUID=%s&brightness=%.2f", homeMonitorUuid, float64(brightnessPct)/100))
	return err
}

func getBrightness() (int, error) {
	body, err := request(fmt.Sprintf("get?UUID=%s&brightness", homeMonitorUuid))
	if err != nil {
		return 0, err
	}
	return parseBrightness(body)
}

func parseBrightness(body string) (int, error) {
	brightnessFloat, err := strconv.ParseFloat(strings.TrimSpace(body), 64)
	if err != nil {
		return 0, err
	}

	return int(math.Round(brightnessFloat * 100)), nil
}

func getTargetBrightness(interpolator func(hour int, minute int) int) int {
	now := time.Now()
	return interpolator(now.Hour(), now.Minute())
}

func smooth(interpolator func(hour int, minute int) int) error {
	reached, err := adjust(interpolator)
	if reached || err != nil {
		return err
	}

	ticker := time.NewTicker(time.Duration(60*1000) * time.Millisecond)
	defer ticker.Stop()

	for range ticker.C {
		reached, err = adjust(interpolator)
		if reached || err != nil {
			return err
		}
	}

	return nil
}

func adjust(interpolator func(hour int, minute int) int) (bool, error) {
	targetBrightness := getTargetBrightness(interpolator)
	currentBrightness, err := getBrightness()
	fmt.Printf("target=%d - current=%d\n", targetBrightness, currentBrightness)
	if err != nil {
		return false, err
	}
	if currentBrightness == targetBrightness {
		fmt.Println("reached target")
		return true, nil
	}

	if targetBrightness > currentBrightness {
		currentBrightness++
	} else {
		currentBrightness--
	}

	if err := setBrightness(currentBrightness); err != nil {
		return false, err
	}

	fmt.Printf("brightness changed to %d%%\n", currentBrightness)
	return false, nil
}
