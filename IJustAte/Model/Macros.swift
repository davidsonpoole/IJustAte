//
//  Macros.swift
//  IJustAte
//

import Foundation

/// Calories and macronutrient grams. `car` is carbohydrates.
struct Macros: Equatable {
    var cal: Double
    var car: Double
    var pro: Double
    var fat: Double

    static let zero = Macros(cal: 0, car: 0, pro: 0, fat: 0)

    static func + (a: Macros, b: Macros) -> Macros {
        Macros(cal: a.cal + b.cal, car: a.car + b.car, pro: a.pro + b.pro, fat: a.fat + b.fat)
    }

    static func * (m: Macros, factor: Double) -> Macros {
        Macros(cal: m.cal * factor, car: m.car * factor, pro: m.pro * factor, fat: m.fat * factor)
    }

    static func / (m: Macros, divisor: Double) -> Macros {
        divisor == 0 ? m : m * (1 / divisor)
    }
}

extension Sequence where Element == Macros {
    var total: Macros { reduce(.zero, +) }
}
