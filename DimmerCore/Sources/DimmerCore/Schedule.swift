import Foundation

private let day: TimeInterval = 24 * 3600

public struct ClockTime: Codable, Hashable, Comparable, Sendable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    public init?(_ hhmm: String) {
        let parts = hhmm.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        self.init(hour: hour, minute: minute)
    }

    public init(stringLiteral hhmm: String) {
        guard let time = ClockTime(hhmm) else { preconditionFailure("clock time \"\(hhmm)\" is not HH:MM") }
        self = time
    }

    public init(from decoder: Decoder) throws {
        let string = try decoder.singleValueContainer().decode(String.self)
        guard let time = ClockTime(string) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "clock time \"\(string)\" is not HH:MM"))
        }
        self = time
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    public var seconds: TimeInterval { TimeInterval(hour * 3600 + minute * 60) }
    public var description: String { String(format: "%02d:%02d", hour, minute) }

    public static func < (a: ClockTime, b: ClockTime) -> Bool { a.seconds < b.seconds }
}

public struct Anchor: Codable, Equatable, Sendable, ExpressibleByStringLiteral {
    public enum Base: Equatable, Sendable {
        case clock(ClockTime)
        case sun(SunEvent)
    }

    public var base: Base
    public var offset: Int
    public var notBefore: ClockTime?
    public var notAfter: ClockTime?

    public init(base: Base, offset: Int = 0, notBefore: ClockTime? = nil, notAfter: ClockTime? = nil) {
        self.base = base
        self.offset = offset
        self.notBefore = notBefore
        self.notAfter = notAfter
    }

    public init(stringLiteral hhmm: String) {
        self.init(base: .clock(ClockTime(stringLiteral: hhmm)))
    }

    public static let dawn = Anchor(base: .sun(.dawn))
    public static let sunrise = Anchor(base: .sun(.sunrise))
    public static let solarNoon = Anchor(base: .sun(.solarNoon))
    public static let sunset = Anchor(base: .sun(.sunset))
    public static let dusk = Anchor(base: .sun(.dusk))

    public func plus(minutes: Int) -> Anchor {
        precondition(notBefore == nil && notAfter == nil, "the offset of an anchor comes before its bounds")
        var anchor = self
        anchor.offset += minutes
        return anchor
    }

    public func minus(minutes: Int) -> Anchor { plus(minutes: -minutes) }

    public func notBefore(_ bound: ClockTime) -> Anchor {
        var anchor = self
        anchor.notBefore = bound
        return anchor
    }

    public func notAfter(_ bound: ClockTime) -> Anchor {
        var anchor = self
        anchor.notAfter = bound
        return anchor
    }

    public func between(_ from: ClockTime, _ to: ClockTime) -> Anchor {
        notBefore(from).notAfter(to)
    }

    public func time(in sun: SunTimes) throws(SunError) -> TimeInterval {
        var at: TimeInterval
        switch base {
        case .clock(let time):
            at = time.seconds
        case .sun(let event):
            guard let time = sun[event] else { throw SunError(description: "the sun has no \(event.rawValue)") }
            at = time
        }
        at += TimeInterval(offset) * 60
        if let notBefore { at = max(at, notBefore.seconds) }
        if let notAfter { at = min(at, notAfter.seconds) }
        return at
    }

    private enum CodingKeys: String, CodingKey { case base, offset, notBefore, notAfter }
    private enum BaseKeys: String, CodingKey { case clock, sun }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let base = try container.nestedContainer(keyedBy: BaseKeys.self, forKey: .base)
        if let clock = try base.decodeIfPresent(ClockTime.self, forKey: .clock) {
            self.base = .clock(clock)
        } else {
            self.base = .sun(try base.decode(SunEvent.self, forKey: .sun))
        }
        offset = try container.decodeIfPresent(Int.self, forKey: .offset) ?? 0
        notBefore = try container.decodeIfPresent(ClockTime.self, forKey: .notBefore)
        notAfter = try container.decodeIfPresent(ClockTime.self, forKey: .notAfter)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        var base = container.nestedContainer(keyedBy: BaseKeys.self, forKey: .base)
        switch self.base {
        case .clock(let time): try base.encode(time, forKey: .clock)
        case .sun(let event): try base.encode(event, forKey: .sun)
        }
        if offset != 0 { try container.encode(offset, forKey: .offset) }
        try container.encodeIfPresent(notBefore, forKey: .notBefore)
        try container.encodeIfPresent(notAfter, forKey: .notAfter)
    }
}

public struct Level: Codable, Equatable, Sendable {
    public var winter: Int
    public var summer: Int

    public init(winter: Int, summer: Int) {
        self.winter = winter
        self.summer = summer
    }

    public func at(_ anchor: Anchor) -> Point { Point(at: anchor, level: self) }

    public func forSeason(_ season: Double) -> Double {
        Double(winter) + (Double(summer) - Double(winter)) * season
    }
}

public struct Point: Codable, Equatable, Sendable {
    public var at: Anchor
    public var level: Level

    public init(at: Anchor, level: Level) {
        self.at = at
        self.level = level
    }

    public static func pct(_ percent: Int) -> Level { Level(winter: percent, summer: percent) }
    public static func pct(_ winter: Int, _ summer: Int) -> Level { Level(winter: winter, summer: summer) }
}

public struct ResolvedPoint: Equatable, Sendable {
    public var at: TimeInterval
    public var pct: Double
}

public struct ScheduleError: Error, Equatable, CustomStringConvertible {
    public var description: String
}

public struct Schedule: Codable, Equatable, Sendable {
    public var points: [Point]

    public init(points: [Point]) {
        self.points = points
    }

    public func resolve(at location: Location, on date: Date, calendar: Calendar = .current) throws(SunError) -> [ResolvedPoint] {
        let sun = SunTimes(at: location, on: date, calendar: calendar)
        return try points.map { point throws(SunError) in
            ResolvedPoint(
                at: (try point.at.time(in: sun).truncatingRemainder(dividingBy: day) + day).truncatingRemainder(dividingBy: day),
                pct: point.level.forSeason(sun.season))
        }
    }

    static func validatedDays(from: Date, calendar: Calendar) -> [Date] {
        (0..<366).map { calendar.date(byAdding: .day, value: $0, to: from)! }
    }

    public func validate(at location: Location, from: Date, calendar: Calendar = .current) throws(ScheduleError) {
        try location.validate()
        guard !points.isEmpty else { throw ScheduleError(description: "schedule has no points") }
        for (i, point) in points.enumerated() {
            for pct in [point.level.winter, point.level.summer] where !(0...100).contains(pct) {
                throw ScheduleError(description: "brightness \(pct)% of point \(i + 1) is not between 0 and 100")
            }
            guard (-1440...1440).contains(point.at.offset) else {
                throw ScheduleError(description: "point \(i + 1) is shifted by \(point.at.offset) min, which is more than a day")
            }
            if let notBefore = point.at.notBefore, let notAfter = point.at.notAfter, notBefore > notAfter {
                throw ScheduleError(description: "point \(i + 1) is not before \(notBefore) and not after \(notAfter), which ends before it starts")
            }
        }
        for date in Self.validatedDays(from: from, calendar: calendar) {
            var formatted: String { date.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()) }
            let resolved: [ResolvedPoint]
            do {
                resolved = try resolve(at: location, on: date, calendar: calendar)
            } catch {
                throw ScheduleError(description: "on \(formatted) \(error.description)")
            }
            if !inListedOrder(resolved) {
                throw ScheduleError(description: "on \(formatted) the points are out of their listed order: \(formatPoints(resolved))")
            }
        }
    }

    public func brightnessAt(_ location: Location, _ date: Date, calendar: Calendar = .current) throws(SunError) -> Int {
        let resolved = try resolve(at: location, on: date, calendar: calendar).sorted { $0.at < $1.at }

        let now = timeOfDay(date, calendar: calendar)
        var start = resolved[resolved.count - 1], end = resolved[0]
        for i in 0..<(resolved.count - 1) where now >= resolved[i].at && now < resolved[i + 1].at {
            start = resolved[i]
            end = resolved[i + 1]
            break
        }

        var span = end.at - start.at
        if span <= 0 { span += day }
        let elapsed = (now - start.at + day).truncatingRemainder(dividingBy: day)
        return Int(start.pct + (end.pct - start.pct) * elapsed / span)
    }

    public func curve(at location: Location, on date: Date, calendar: Calendar = .current) throws(SunError) -> [ResolvedPoint] {
        let points = try resolve(at: location, on: date, calendar: calendar).sorted { $0.at < $1.at }
        guard let first = points.first, let last = points.last else { return [] }
        let midnight = last.pct + (first.pct - last.pct) * (day - last.at) / (first.at + day - last.at)
        return [ResolvedPoint(at: 0, pct: midnight)] + points + [ResolvedPoint(at: day, pct: midnight)]
    }
}

func inListedOrder(_ points: [ResolvedPoint]) -> Bool {
    var wraps = 0
    for (i, point) in points.enumerated() where points[(i + 1) % points.count].at <= point.at {
        wraps += 1
    }
    return wraps == 1
}

public func formatPoints(_ points: [ResolvedPoint]) -> String {
    points.map { point in
        let minutes = Int(point.at) / 60
        return String(format: "%02d:%02d %.0f%%", minutes / 60, minutes % 60, point.pct)
    }.joined(separator: " ")
}

extension Schedule {
    public func nextPoint(after date: Date, at location: Location, calendar: Calendar = .current) throws(SunError) -> Date {
        let now = timeOfDay(date, calendar: calendar)
        if let next = try resolve(at: location, on: date, calendar: calendar).map(\.at).filter({ $0 > now }).min() {
            return date.at(next, calendar: calendar)
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: date)!
        let first = try resolve(at: location, on: tomorrow, calendar: calendar).map(\.at).min()!
        return tomorrow.at(first, calendar: calendar)
    }
}

extension Date {
    fileprivate func at(_ timeOfDay: TimeInterval, calendar: Calendar) -> Date {
        let seconds = Int(timeOfDay)
        return calendar.date(bySettingHour: seconds / 3600, minute: seconds / 60 % 60, second: seconds % 60, of: self)
            ?? calendar.startOfDay(for: self).addingTimeInterval(timeOfDay)
    }
}
