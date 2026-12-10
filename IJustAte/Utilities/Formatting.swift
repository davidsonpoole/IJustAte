//
//  Formatting.swift
//  IJustAte
//

import Foundation

extension Date {
    /// Midnight to midnight of this date's day.
    var dayRange: Range<Date> {
        let start = Calendar.current.startOfDay(for: self)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        return start..<end
    }

    var isToday: Bool { Calendar.current.isDateInToday(self) }

    func addingDays(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self)!
    }

    /// "Today", "Yesterday", or a short date.
    var dayTitle: String {
        if Calendar.current.isDateInToday(self) { return "Today" }
        if Calendar.current.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension Double {
    /// 120, 1.5, 0.3: whole numbers without a decimal, otherwise one place.
    var macroText: String {
        formatted(.number.precision(.fractionLength(0...1)))
    }

    var caloriesText: String {
        formatted(.number.precision(.fractionLength(0)))
    }

    /// "1 serving", "1.5 servings".
    var servingsText: String {
        let number = formatted(.number.precision(.fractionLength(0...2)))
        return self == 1 ? "\(number) serving" : "\(number) servings"
    }
}
