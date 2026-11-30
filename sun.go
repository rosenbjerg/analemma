package main

import (
	"fmt"
	"math"
	"time"
)

const (
	axialTilt          = 23.44
	sunriseElevation   = -0.833
	civilDawnElevation = -6
)

type location struct {
	lat, lon float64
}

type sunTimes struct {
	dawn, sunrise, solarNoon, sunset, dusk time.Duration
	season                                 float64
}

func sunTimesOn(loc location, date time.Time) (sunTimes, error) {
	midnightUTC := time.Date(date.Year(), date.Month(), date.Day(), 0, 0, 0, 0, time.UTC)
	declination, equationOfTime := solarPosition(midnightUTC.Add(time.Duration((12 - loc.lon/15) * float64(time.Hour))))
	noonMinutes := 720 - 4*loc.lon - equationOfTime

	at := func(minutes float64) time.Duration {
		return timeOfDay(midnightUTC.Add(time.Duration(minutes * float64(time.Minute))).In(date.Location()))
	}
	crossing := func(elevation float64, rising bool) (time.Duration, error) {
		lat, decl := radians(loc.lat), radians(declination)
		cosHourAngle := (math.Sin(radians(elevation)) - math.Sin(lat)*math.Sin(decl)) / (math.Cos(lat) * math.Cos(decl))
		if cosHourAngle < -1 || cosHourAngle > 1 {
			return 0, fmt.Errorf("the sun does not cross %.1f° on %s", elevation, date.Format(time.DateOnly))
		}
		offset := 4 * degrees(math.Acos(cosHourAngle))
		if rising {
			offset = -offset
		}
		return at(noonMinutes + offset), nil
	}

	var s sunTimes
	var err error
	if s.dawn, err = crossing(civilDawnElevation, true); err != nil {
		return sunTimes{}, err
	}
	if s.sunrise, err = crossing(sunriseElevation, true); err != nil {
		return sunTimes{}, err
	}
	if s.sunset, err = crossing(sunriseElevation, false); err != nil {
		return sunTimes{}, err
	}
	if s.dusk, err = crossing(civilDawnElevation, false); err != nil {
		return sunTimes{}, err
	}
	s.solarNoon = at(noonMinutes)

	lowestPeak := 90 - math.Abs(loc.lat) - axialTilt
	highestPeak := 90 - max(0, math.Abs(loc.lat)-axialTilt)
	peak := 90 - math.Abs(loc.lat-declination)
	s.season = min(1, max(0, (peak-lowestPeak)/(highestPeak-lowestPeak)))
	return s, nil
}

func solarPosition(t time.Time) (declination, equationOfTime float64) {
	julianDay := float64(t.Unix())/86400 + 2440587.5
	c := (julianDay - 2451545) / 36525
	meanLongitude := math.Mod(280.46646+c*(36000.76983+c*0.0003032), 360)
	meanAnomaly := 357.52911 + c*(35999.05029-0.0001537*c)
	eccentricity := 0.016708634 - c*(0.000042037+0.0000001267*c)
	center := math.Sin(radians(meanAnomaly))*(1.914602-c*(0.004817+0.000014*c)) +
		math.Sin(radians(2*meanAnomaly))*(0.019993-0.000101*c) +
		math.Sin(radians(3*meanAnomaly))*0.000289
	omega := radians(125.04 - 1934.136*c)
	apparentLongitude := meanLongitude + center - 0.00569 - 0.00478*math.Sin(omega)
	meanObliquity := 23 + (26+(21.448-c*(46.815+c*(0.00059-c*0.001813)))/60)/60
	obliquity := meanObliquity + 0.00256*math.Cos(omega)

	declination = degrees(math.Asin(math.Sin(radians(obliquity)) * math.Sin(radians(apparentLongitude))))

	y := math.Pow(math.Tan(radians(obliquity/2)), 2)
	l, m := radians(meanLongitude), radians(meanAnomaly)
	equationOfTime = 4 * degrees(y*math.Sin(2*l)-2*eccentricity*math.Sin(m)+
		4*eccentricity*y*math.Sin(m)*math.Cos(2*l)-
		0.5*y*y*math.Sin(4*l)-1.25*eccentricity*eccentricity*math.Sin(2*m))
	return declination, equationOfTime
}

func timeOfDay(t time.Time) time.Duration {
	hour, minute, second := t.Clock()
	return time.Duration(hour)*time.Hour + time.Duration(minute)*time.Minute + time.Duration(second)*time.Second
}

func radians(deg float64) float64 { return deg * math.Pi / 180 }
func degrees(rad float64) float64 { return rad * 180 / math.Pi }
