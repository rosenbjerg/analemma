import Foundation

public struct DisplaySettings: Codable, Equatable, Sendable {
    public var name: String
    public var schedule: Schedule

    public init(name: String, schedule: Schedule) {
        self.name = name
        self.schedule = schedule
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var location: Location
    public var displays: [String: DisplaySettings]

    public init(location: Location, displays: [String: DisplaySettings]) {
        self.location = location
        self.displays = displays
    }

    public static func defaultSchedule(at location: Location, from: Date, calendar: Calendar = .current) -> Schedule {
        let year = Schedule.validatedDays(from: from, calendar: calendar).map { SunTimes(at: location, on: $0, calendar: calendar) }
        return Schedule(points: followTheSun.points.map { point in
            guard case .sun(let event) = point.at.base, year.contains(where: { $0[event] == nil }),
                  let bound = point.at.notAfter ?? point.at.notBefore else { return point }
            return point.level.at(Anchor(base: .clock(bound)))
        })
    }

    private static let followTheSun = Schedule(points: [
        .pct(3).at(.dawn.notBefore("06:00")),
        .pct(20).at(.sunrise.plus(minutes: 60).notBefore("07:30")),
        .pct(25, 35).at(.solarNoon),
        .pct(25).at(.sunset.minus(minutes: 60).notAfter("19:00")),
        .pct(10).at(.sunset.between("18:00", "20:30")),
        .pct(3).at("22:00"),
    ])

    public static let initial = Settings(location: Location(near: .current), displays: [:])
}

extension Location {
    public init(near timeZone: TimeZone) {
        self.init(near: timeZone, zoneTable: (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? "")
    }

    init(near timeZone: TimeZone, zoneTable: String) {
        let row = zoneTable.split(separator: "\n")
            .map { $0.split(separator: "\t") }
            .first { $0.count > 2 && $0[2] == timeZone.identifier }
        self = row.flatMap { Location(iso6709: $0[1]) }
            ?? Location(lat: 0, lon: min(180, Double(timeZone.secondsFromGMT()) / 240))
    }

    private init?(iso6709 text: Substring) {
        guard let match = text.wholeMatch(of: /([+-])(\d{2})(\d{2})(\d{2})?([+-])(\d{3})(\d{2})(\d{2})?/) else { return nil }
        func degrees(_ sign: Substring, _ degrees: Substring, _ minutes: Substring, _ seconds: Substring?) -> Double {
            let value = Double(degrees)! + Double(minutes)! / 60 + (seconds.flatMap { Double($0) } ?? 0) / 3600
            let rounded = (value * 100).rounded() / 100
            return sign == "-" ? -rounded : rounded
        }
        let (_, latSign, lat, latMinutes, latSeconds, lonSign, lon, lonMinutes, lonSeconds) = match.output
        self.init(lat: degrees(latSign, lat, latMinutes, latSeconds), lon: degrees(lonSign, lon, lonMinutes, lonSeconds))
    }
}
