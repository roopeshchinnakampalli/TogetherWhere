import Foundation

/// Calendar days, kept as "2027-04-15" so that time zones can't move them.
enum Day {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }()

    static func date(_ day: String) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? .now
    }

    static func string(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func adding(_ days: Int, to day: String) -> String {
        string(calendar.date(byAdding: .day, value: days, to: date(day)) ?? .now)
    }

    /// Days from one day to another, below zero when the other is earlier
    static func between(_ from: String, _ to: String) -> Int { calendar.dateComponents([.day], from: date(from), to: date(to)).day ?? 0 }

    static func number(_ day: String) -> Int { calendar.component(.day, from: date(day)) }

    static func range(_ start: String, nights: Int) -> String {
        let first = date(start), last = date(adding(nights, to: start))
        let short = Date.FormatStyle.dateTime.month(.abbreviated).day()
        // A day trip is one day
        if nights <= 0 { return first.formatted(short) }
        return calendar.isDate(first, equalTo: last, toGranularity: .month)
            ? "\(first.formatted(short)) to \(calendar.component(.day, from: last))"
            : "\(first.formatted(short)) to \(last.formatted(short))"
    }
}

func plural(_ count: Int, _ word: String, _ many: String? = nil) -> String { "\(count) \(count == 1 ? word : many ?? word + "s")" }
