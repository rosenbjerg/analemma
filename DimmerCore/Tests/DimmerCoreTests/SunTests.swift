import Foundation
import Testing
@testable import DimmerCore

let aalborg = Location(lat: 57.05, lon: 9.92)
let oslo = Location(lat: 59.91, lon: 10.75)
let tromso = Location(lat: 69.65, lon: 18.96)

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

@Test func midnightSunLeavesOnlySolarNoon() {
    let sun = SunTimes(at: tromso, on: date(2026, 6, 21), calendar: copenhagen)
    #expect(SunEvent.allCases.filter { sun[$0] != nil } == [.solarNoon])
}

@Test func duskAfterMidnightCountsFromTheDayItBelongsTo() throws {
    let dusk = try #require(SunTimes(at: oslo, on: date(2026, 6, 21), calendar: copenhagen).dusk)
    #expect(abs(dusk - hm(24, 28)) <= 120)
}
