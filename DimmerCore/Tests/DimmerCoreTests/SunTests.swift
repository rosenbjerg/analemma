import Foundation
import Testing
@testable import DimmerCore

let aalborg = Location(lat: 57.05, lon: 9.92)
let oslo = Location(lat: 59.91, lon: 10.75)
let tromso = Location(lat: 69.65, lon: 18.96)
let reykjavik = Location(lat: 64.15, lon: -21.85)

let copenhagen: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
    return calendar
}()

func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    copenhagen.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

func hm(_ hour: Int, _ minute: Int) -> TimeInterval {
    TimeInterval(hour * 3600 + minute * 60)
}

@Test(arguments: [
    (1, SunTimes(dawn: hm(8, 2), sunrise: hm(8, 48), solarNoon: hm(12, 30), sunset: hm(16, 13), dusk: hm(16, 59))),
    (7, SunTimes(dawn: hm(3, 48), sunrise: hm(4, 48), solarNoon: hm(13, 26), sunset: hm(22, 4), dusk: hm(23, 4))),
])
func sunTimesInAalborg(month: Int, want: SunTimes) throws {
    let got = SunTimes(at: aalborg, on: date(2026, month, 15), calendar: copenhagen)
    for event in SunEvent.allCases {
        #expect(abs(try #require(got[event]) - #require(want[event])) <= 120, "15/\(month) \(event)")
    }
}

@Test(arguments: [(12, 0.0), (3, 0.5), (6, 1.0)])
func seasonFollowsTheSolstices(month: Int, want: Double) {
    let got = SunTimes(at: aalborg, on: date(2026, month, 21), calendar: copenhagen)
    #expect(abs(got.season - want) <= 0.03)
}

@Test(arguments: [("57.05", 57.05), ("57,05", 57.05), (" -9,92 ", -9.92), ("120", 120)])
func degreesAcceptADotOrAComma(text: String, want: Double) throws {
    #expect(try DegreesFormat(locale: Locale(identifier: "da_DK")).parseStrategy.parse(text) == want)
}

@Test(arguments: ["", "north", "1.234,5", "nan", "inf"])
func malformedDegreesAreRejected(text: String) {
    #expect(throws: CocoaError.self) { try DegreesFormat().parseStrategy.parse(text) }
}

@Test(arguments: [("da_DK", "-1057,05"), ("en_US", "-1057.05"), ("sv_SE", "-1057,05")])
func degreesReadBackAsWritten(locale: String, want: String) throws {
    let format = DegreesFormat(locale: Locale(identifier: locale))
    #expect(format.format(-1057.05) == want)
    #expect(try format.parseStrategy.parse(want) == -1057.05)
}

@Test(arguments: [Location(lat: 5705, lon: 9.92), Location(lat: -90.1, lon: 0), Location(lat: 57.05, lon: 992), Location(lat: .nan, lon: 0)])
func locationsOffTheGlobeAreRejected(location: Location) {
    #expect(throws: ScheduleError.self) { try location.validate() }
    #expect(throws: ScheduleError.self) {
        try Schedule(points: [.pct(30).at("12:00")]).validate(at: location, from: date(2026, 1, 1), calendar: copenhagen)
    }
}

@Test func midnightSunLeavesOnlySolarNoon() {
    let sun = SunTimes(at: tromso, on: date(2026, 6, 21), calendar: copenhagen)
    #expect(SunEvent.allCases.filter { sun[$0] != nil } == [.solarNoon])
}

@Test func duskAfterMidnightCountsFromTheDayItBelongsTo() throws {
    let dusk = try #require(SunTimes(at: oslo, on: date(2026, 6, 21), calendar: copenhagen).dusk)
    #expect(abs(dusk - hm(24, 28)) <= 120)
}

@Test(arguments: [
    ("Europe/Copenhagen", Location(lat: 55.67, lon: 12.58)),
    ("America/New_York", Location(lat: 40.71, lon: -74.01)),
    ("Asia/Tokyo", Location(lat: 0, lon: 135)),
])
func locationComesFromTheTimeZone(identifier: String, want: Location) throws {
    let table = """
    # code\tcoordinates\tTZ\tcomments
    DK\t+5540+01235\tEurope/Copenhagen
    US\t+404251-0740023\tAmerica/New_York\tEastern (most areas)
    """
    let timeZone = try #require(TimeZone(identifier: identifier))
    #expect(Location(near: timeZone, zoneTable: table) == want)
}
