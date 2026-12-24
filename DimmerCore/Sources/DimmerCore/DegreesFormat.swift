import Foundation

public struct DegreesFormat: ParseableFormatStyle {
    public struct Strategy: ParseStrategy {
        // Don't parse with the locale's number format: where the comma is the decimal separator, it reads 57.05 as 5705.
        public func parse(_ text: String) throws -> Double {
            let number = text.trimmingCharacters(in: .whitespaces).replacing(",", with: ".")
            guard let degrees = Double(number), degrees.isFinite else { throw CocoaError(.formatting) }
            return degrees
        }
    }

    public var locale: Locale
    public var parseStrategy: Strategy { Strategy() }

    public init(locale: Locale = .autoupdatingCurrent) {
        self.locale = locale
    }

    public func locale(_ locale: Locale) -> DegreesFormat { DegreesFormat(locale: locale) }

    public func format(_ degrees: Double) -> String {
        let number = degrees.formatted(
            .number.precision(.fractionLength(0...4)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
        return locale.decimalSeparator == "," ? number.replacing(".", with: ",") : number
    }
}
