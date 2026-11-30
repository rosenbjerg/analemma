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

func setBrightness(uuid string, brightnessPct int) error {
	_, err := request(fmt.Sprintf("set?UUID=%s&brightness=%.2f", uuid, float64(brightnessPct)/100))
	return err
}

func getBrightness(uuid string) (int, error) {
	body, err := request(fmt.Sprintf("get?UUID=%s&brightness", uuid))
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

func smooth(uuid string, interpolator func(hour int, minute int) int) error {
	reached, err := adjust(uuid, interpolator)
	if reached || err != nil {
		return err
	}

	ticker := time.NewTicker(time.Duration(60*1000) * time.Millisecond)
	defer ticker.Stop()

	for range ticker.C {
		reached, err = adjust(uuid, interpolator)
		if reached || err != nil {
			return err
		}
	}

	return nil
}

func adjust(uuid string, interpolator func(hour int, minute int) int) (bool, error) {
	targetBrightness := getTargetBrightness(interpolator)
	currentBrightness, err := getBrightness(uuid)
	fmt.Printf("%s: target=%d - current=%d\n", uuid, targetBrightness, currentBrightness)
	if err != nil {
		return false, err
	}
	if currentBrightness == targetBrightness {
		fmt.Printf("%s: reached target\n", uuid)
		return true, nil
	}

	if targetBrightness > currentBrightness {
		currentBrightness++
	} else {
		currentBrightness--
	}

	if err := setBrightness(uuid, currentBrightness); err != nil {
		return false, err
	}

	fmt.Printf("%s: brightness changed to %d%%\n", uuid, currentBrightness)
	return false, nil
}
