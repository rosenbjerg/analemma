import Charts
import DimmerCore
import SwiftUI

struct ScheduleChart: View {
    let schedule: Schedule
    let location: Location

    private struct Series: Identifiable {
        var name: String
        var curve: [ResolvedPoint]
        var id: String { name }
    }

    var body: some View {
        let now = Date()
        let today = (try? schedule.resolve(at: location, on: now)) ?? []
        Chart {
            ForEach(series(now)) { series in
                ForEach(Array(series.curve.enumerated()), id: \.offset) { _, point in
                    LineMark(x: .value("Time", point.at / 3600), y: .value("Brightness", point.pct),
                             series: .value("Day", series.name))
                        .foregroundStyle(by: .value("Day", series.name))
                        .lineStyle(StrokeStyle(lineWidth: series.name == "Today" ? 2.5 : 1.5))
                }
            }
            ForEach(Array(today.enumerated()), id: \.offset) { i, point in
                PointMark(x: .value("Time", point.at / 3600), y: .value("Brightness", point.pct))
                    .foregroundStyle(Color.accentColor)
                    .annotation(position: .top) { Text("\(i + 1)").font(.caption2) }
            }
            RuleMark(x: .value("Now", timeOfDay(now, calendar: .current) / 3600))
                .foregroundStyle(Color.primary.opacity(0.4))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .chartForegroundStyleScale([
            "Today": Color.accentColor,
            "21 June": Color.orange.opacity(0.5),
            "21 December": Color.purple.opacity(0.45),
        ])
        .chartXScale(domain: 0...24)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks(values: Array(stride(from: 0.0, through: 24, by: 3))) { value in
                AxisGridLine()
                AxisValueLabel { Text(String(format: "%02d:00", Int(value.as(Double.self) ?? 0))) }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                AxisGridLine()
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0) %") }
            }
        }
        .frame(height: 200)
    }

    private func series(_ now: Date) -> [Series] {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: now)
        let days: [(String, Date?)] = [
            ("21 December", calendar.date(from: DateComponents(year: year, month: 12, day: 21))),
            ("21 June", calendar.date(from: DateComponents(year: year, month: 6, day: 21))),
            ("Today", now),
        ]
        return days.compactMap { name, date in
            guard let date, let curve = try? schedule.curve(at: location, on: date), !curve.isEmpty else { return nil }
            return Series(name: name, curve: curve)
        }
    }
}
