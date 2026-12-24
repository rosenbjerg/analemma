import Foundation

public struct Location: Codable, Equatable, Sendable {
    public var lat: Double
    public var lon: Double

    public init(lat: Double, lon: Double) {
        self.lat = lat
        self.lon = lon
    }

    public func validate() throws(ScheduleError) {
        guard (-90...90).contains(lat) else { throw ScheduleError(description: "latitude \(lat) is not between -90 and 90") }
        guard (-180...180).contains(lon) else { throw ScheduleError(description: "longitude \(lon) is not between -180 and 180") }
    }
}

public enum SunEvent: String, Codable, CaseIterable, Sendable {
    case dawn, sunrise, solarNoon, sunset, dusk
}

public struct SunError: Error, Equatable, CustomStringConvertible {
    public var description: String
}

public struct SunTimes: Equatable, Sendable {
    public var dawn: TimeInterval?
    public var sunrise: TimeInterval?
    public var solarNoon: TimeInterval
    public var sunset: TimeInterval?
    public var dusk: TimeInterval?
    public var season: Double

    public init(dawn: TimeInterval? = nil, sunrise: TimeInterval? = nil, solarNoon: TimeInterval = 0,
                sunset: TimeInterval? = nil, dusk: TimeInterval? = nil, season: Double = 0) {
        self.dawn = dawn
        self.sunrise = sunrise
        self.solarNoon = solarNoon
        self.sunset = sunset
        self.dusk = dusk
        self.season = season
    }

    public subscript(event: SunEvent) -> TimeInterval? {
        switch event {
        case .dawn: dawn
        case .sunrise: sunrise
        case .solarNoon: solarNoon
        case .sunset: sunset
        case .dusk: dusk
        }
    }

    public init(at location: Location, on date: Date, calendar: Calendar) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let midnightUTC = utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!

        let (declination, equationOfTime) = solarPosition(midnightUTC.addingTimeInterval((12 - location.lon / 15) * 3600))
        let noonMinutes = 720 - 4 * location.lon - equationOfTime

        let noon = midnightUTC.addingTimeInterval(noonMinutes * 60)
        let noonDay = calendar.startOfDay(for: noon)

        // Don't wrap a dusk after midnight to the early morning: an anchor's bounds would then clamp it to the wrong end.
        func at(_ time: Date) -> TimeInterval {
            let days = calendar.dateComponents([.day], from: noonDay, to: calendar.startOfDay(for: time)).day!
            return timeOfDay(time, calendar: calendar) + TimeInterval(days) * 24 * 3600
        }
        func crossing(_ elevation: Double, rising: Bool) -> TimeInterval? {
            let lat = radians(location.lat), decl = radians(declination)
            let cosHourAngle = (sin(radians(elevation)) - sin(lat) * sin(decl)) / (cos(lat) * cos(decl))
            guard (-1...1).contains(cosHourAngle) else { return nil }
            let offset = 4 * degrees(acos(cosHourAngle))
            return at(noon.addingTimeInterval((rising ? -offset : offset) * 60))
        }

        dawn = crossing(civilDawnElevation, rising: true)
        sunrise = crossing(sunriseElevation, rising: true)
        sunset = crossing(sunriseElevation, rising: false)
        dusk = crossing(civilDawnElevation, rising: false)
        solarNoon = at(noon)

        let lowestPeak = 90 - abs(location.lat) - axialTilt
        let highestPeak = 90 - max(0, abs(location.lat) - axialTilt)
        let peak = 90 - abs(location.lat - declination)
        season = min(1, max(0, (peak - lowestPeak) / (highestPeak - lowestPeak)))
    }
}

private let axialTilt = 23.44
private let sunriseElevation = -0.833
private let civilDawnElevation = -6.0

private func solarPosition(_ t: Date) -> (declination: Double, equationOfTime: Double) {
    let julianDay = t.timeIntervalSince1970 / 86400 + 2440587.5
    let c = (julianDay - 2451545) / 36525
    let meanLongitude = fmod(280.46646 + c * (36000.76983 + c * 0.0003032), 360)
    let meanAnomaly = 357.52911 + c * (35999.05029 - 0.0001537 * c)
    let eccentricity = 0.016708634 - c * (0.000042037 + 0.0000001267 * c)
    let center = sin(radians(meanAnomaly)) * (1.914602 - c * (0.004817 + 0.000014 * c))
        + sin(radians(2 * meanAnomaly)) * (0.019993 - 0.000101 * c)
        + sin(radians(3 * meanAnomaly)) * 0.000289
    let omega = radians(125.04 - 1934.136 * c)
    let apparentLongitude = meanLongitude + center - 0.00569 - 0.00478 * sin(omega)
    let meanObliquity = 23 + (26 + (21.448 - c * (46.815 + c * (0.00059 - c * 0.001813))) / 60) / 60
    let obliquity = meanObliquity + 0.00256 * cos(omega)

    let declination = degrees(asin(sin(radians(obliquity)) * sin(radians(apparentLongitude))))

    let y = pow(tan(radians(obliquity / 2)), 2)
    let l = radians(meanLongitude), m = radians(meanAnomaly)
    let e = eccentricity
    let equationOfTime = 4 * degrees(y * sin(2 * l) - 2 * e * sin(m)
        + 4 * e * y * sin(m) * cos(2 * l)
        - 0.5 * y * y * sin(4 * l) - 1.25 * e * e * sin(2 * m))
    return (declination, equationOfTime)
}

public func timeOfDay(_ date: Date, calendar: Calendar) -> TimeInterval {
    let c = calendar.dateComponents([.hour, .minute, .second], from: date)
    return TimeInterval(c.hour! * 3600 + c.minute! * 60 + c.second!)
}

private func radians(_ deg: Double) -> Double { deg * .pi / 180 }
private func degrees(_ rad: Double) -> Double { rad * 180 / .pi }
