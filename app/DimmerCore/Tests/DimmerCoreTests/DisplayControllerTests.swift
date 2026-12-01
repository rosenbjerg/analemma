import Foundation
import Synchronization
import Testing
@testable import DimmerCore

private actor FakeMonitor: BrightnessDevice {
    var current: UInt16
    let maximum: UInt16
    var writes: [UInt16] = []
    var failing = false

    init(current: UInt16, maximum: UInt16 = 100) {
        self.current = current
        self.maximum = maximum
    }

    func read() throws(DDCError) -> (current: UInt16, maximum: UInt16) {
        if failing { throw .readFailed(-1) }
        return (current, maximum)
    }

    func write(_ value: UInt16) throws(DDCError) {
        if failing { throw .writeFailed(-1) }
        writes.append(value)
        current = value
    }

    func fail() { failing = true }
}

private final class Box<Value: Sendable>: Sendable {
    private let mutex: Mutex<Value>

    init(_ value: Value) { mutex = Mutex(value) }

    var value: Value {
        get { mutex.withLock { $0 } }
        set { mutex.withLock { $0 = newValue } }
    }
}

private struct Harness {
    let monitor: FakeMonitor
    let clock: Box<Date>
    let opens = Box(0)
    let controller: DisplayController

    init(current: UInt16, at time: Date) {
        let monitor = FakeMonitor(current: current)
        let clock = Box(time)
        let opens = self.opens
        self.monitor = monitor
        self.clock = clock
        controller = DisplayController(
            uuid: "test",
            schedule: Schedule(points: [.pct(10).at("04:00"), .pct(40).at("10:00"), .pct(0).at("22:00")]),
            location: aalborg, calendar: copenhagen,
            open: { opens.value += 1; return monitor },
            now: { clock.value })
    }

    func set(_ time: Date) { clock.value = time }
}

@Test func oneTickStepsOnePercent() async {
    let h = Harness(current: 20, at: date(2026, 3, 1, 7))
    await h.controller.tick()
    #expect(await h.monitor.writes == [21])
    #expect(await h.controller.status == .init(mode: .following, current: 21, target: 25))
}

@Test func jumpWritesTheTargetOnce() async {
    let h = Harness(current: 20, at: date(2026, 3, 1, 7))
    await h.controller.jump()
    await h.controller.tick()
    #expect(await h.monitor.writes == [25])
}

@Test func overrideHoldsUntilTheNextPointThenRampsBack() async {
    let h = Harness(current: 25, at: date(2026, 3, 1, 7))
    await h.controller.setManual(60)
    #expect(await h.controller.status.mode == .manual(until: date(2026, 3, 1, 10)))

    h.set(date(2026, 3, 1, 9, 59))
    await h.controller.tick()
    #expect(await h.monitor.writes == [60])

    h.set(date(2026, 3, 1, 10))
    await h.controller.tick()
    #expect(await h.monitor.writes == [60, 59])
    #expect(await h.controller.status.mode == .following)
}

@Test func overrideEndsWhenTheTargetCrossesTheManualLevel() async {
    let h = Harness(current: 25, at: date(2026, 3, 1, 7))
    await h.controller.setManual(28)

    h.set(date(2026, 3, 1, 7, 30))
    await h.controller.tick()
    #expect(await h.monitor.writes == [28])

    h.set(date(2026, 3, 1, 8))
    await h.controller.tick()
    #expect(await h.monitor.writes == [28, 29])
    #expect(await h.controller.status == .init(mode: .following, current: 29, target: 30))
}

@Test func overrideAfterTheLastPointLastsUntilTomorrowsFirst() async {
    let h = Harness(current: 1, at: date(2026, 3, 1, 23))
    await h.controller.setManual(50)
    #expect(await h.controller.status.mode == .manual(until: date(2026, 3, 2, 4)))
}

@Test func resumeHandsBackAtOnce() async {
    let h = Harness(current: 25, at: date(2026, 3, 1, 7))
    await h.controller.setManual(60)
    await h.controller.resume()
    #expect(await h.monitor.writes == [60, 59])
}

@Test func aFailingDeviceIsReportedAndNotRetriedAtEachTick() async {
    let h = Harness(current: 20, at: date(2026, 3, 1, 7))
    await h.monitor.fail()
    await h.controller.tick()
    #expect(await h.controller.status.mode == .unavailable("DDC read failed: 0xffffffff"))

    h.set(date(2026, 3, 1, 7, 1))
    await h.controller.tick()
    #expect(h.opens.value == 1)

    h.set(date(2026, 3, 1, 7, 5))
    await h.controller.tick()
    #expect(h.opens.value == 2)

    await h.controller.reconnect()
    #expect(h.opens.value == 3)
}

@Test(arguments: [
    (date(2026, 3, 1, 7), date(2026, 3, 1, 10)),
    (date(2026, 3, 1, 10), date(2026, 3, 1, 22)),
    (date(2026, 3, 1, 22, 30), date(2026, 3, 2, 4)),
])
func nextPoint(after: Date, want: Date) throws {
    let schedule = Schedule(points: [.pct(10).at("04:00"), .pct(40).at("10:00"), .pct(0).at("22:00")])
    #expect(try schedule.nextPoint(after: after, at: aalborg, calendar: copenhagen) == want)
}
