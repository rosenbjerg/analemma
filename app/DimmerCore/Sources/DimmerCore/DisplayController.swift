import Foundation
import os

public protocol BrightnessDevice: Sendable {
    func read() async throws(DDCError) -> (current: UInt16, maximum: UInt16)
    func write(_ value: UInt16) async throws(DDCError)
}

public actor DisplayController {
    public struct Status: Equatable, Sendable {
        public enum Mode: Equatable, Sendable {
            case starting
            case following
            case manual(until: Date)
            case unavailable(String)
        }

        public var mode: Mode
        public var current: Int?
        public var target: Int?
    }

    public static let tickInterval: Duration = .seconds(30)
    static let retryInterval: TimeInterval = 300

    private struct Manual {
        var level: Int
        var until: Date
        var targetWasAbove: Bool
    }

    public let uuid: String
    private let schedule: Schedule
    private let location: Location
    private let calendar: Calendar
    private let open: @Sendable () async throws(DDCError) -> any BrightnessDevice
    private let now: @Sendable () -> Date
    private let onChange: @Sendable (Status) -> Void
    private let log = Logger(subsystem: "dk.evening-dimmer", category: "controller")

    private var device: (any BrightnessDevice)?
    private var maximum: UInt16?
    private var manual: Manual?
    private var retryAt: Date?
    public private(set) var status = Status(mode: .starting)

    public init(
        uuid: String, schedule: Schedule, location: Location, calendar: Calendar = .current,
        open: @escaping @Sendable () async throws(DDCError) -> any BrightnessDevice,
        now: @escaping @Sendable () -> Date = { Date() },
        onChange: @escaping @Sendable (Status) -> Void = { _ in }
    ) {
        self.uuid = uuid
        self.schedule = schedule
        self.location = location
        self.calendar = calendar
        self.open = open
        self.now = now
        self.onChange = onChange
    }

    public func run() async {
        await jump()
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.tickInterval)
            await tick()
        }
    }

    public func tick() async {
        await adjust(jump: false)
    }

    public func jump() async {
        retryAt = nil
        await adjust(jump: true)
    }

    public func reconnect() async {
        device = nil
        await jump()
    }

    public func setManual(_ pct: Int) async {
        let now = now()
        guard let device = await connectedDevice(now) else { return }
        do {
            let maximum: UInt16
            if let known = self.maximum {
                maximum = known
            } else {
                maximum = try await device.read().maximum
                self.maximum = maximum
            }
            try await device.write(percentOf(pct, maximum))
            log.info("\(self.uuid, privacy: .public): set by hand to \(pct)%")
            let target = try schedule.brightnessAt(location, now, calendar: calendar)
            if target == pct {
                manual = nil
                publish(.following, current: pct, target: target)
            } else {
                let until = try schedule.nextPoint(after: now, at: location, calendar: calendar)
                manual = Manual(level: pct, until: until, targetWasAbove: target > pct)
                publish(.manual(until: until), current: pct, target: target)
            }
        } catch {
            fail(error, at: now)
        }
    }

    public func resume() async {
        manual = nil
        await adjust(jump: false)
    }

    private func adjust(jump: Bool) async {
        let now = now()
        guard let device = await connectedDevice(now) else { return }
        do {
            let pct = try schedule.brightnessAt(location, now, calendar: calendar)
            if let manual {
                let crossed = pct == manual.level || (pct > manual.level) != manual.targetWasAbove
                if now < manual.until && !crossed {
                    publish(.manual(until: manual.until), current: manual.level, target: pct)
                    return
                }
                log.info("\(self.uuid, privacy: .public): schedule takes over from \(manual.level)%")
                self.manual = nil
            }

            var (current, maximum) = try await device.read()
            self.maximum = maximum
            let target = percentOf(pct, maximum)
            if current != target {
                let next = jump ? target : stepToward(current, target, maximum)
                try await device.write(next)
                log.info("\(self.uuid, privacy: .public): \(current) → \(next) of \(maximum), target \(target)")
                current = next
            }
            publish(.following, current: Int((Double(current) * 100 / Double(maximum)).rounded()), target: pct)
        } catch {
            fail(error, at: now)
        }
    }

    private func connectedDevice(_ now: Date) async -> (any BrightnessDevice)? {
        if let device { return device }
        if let retryAt, now < retryAt { return nil }
        do {
            let device = try await open()
            self.device = device
            retryAt = nil
            return device
        } catch {
            fail(error, at: now)
            return nil
        }
    }

    private func fail(_ error: any Error, at now: Date) {
        device = nil
        maximum = nil
        retryAt = now.addingTimeInterval(Self.retryInterval)
        log.error("\(self.uuid, privacy: .public): \(String(describing: error), privacy: .public)")
        publish(.unavailable(String(describing: error)), current: nil, target: status.target)
    }

    private func publish(_ mode: Status.Mode, current: Int?, target: Int?) {
        let status = Status(mode: mode, current: current, target: target)
        guard status != self.status else { return }
        self.status = status
        onChange(status)
    }
}
