//
//  PlateDraft.swift
//  IJustAte
//

import Foundation

/// One food found in a plate photo, waiting for the user to confirm it.
///
/// Either `match` is an existing catalog food and `servings` counts its
/// servings, or `match` is nil and saving creates a new food whose one serving
/// is `estimate` (the portion in the photo).
struct PlateDraft: Identifiable {
    let id = UUID()
    var name: String
    var match: FoodEntity?
    var servings: Double
    /// Macros of one serving when this becomes a new food.
    var estimate: Macros
    /// "about 1 cup", from the photo.
    var portion: String
    var confidence: Confidence
    var included = true

    enum Confidence: String {
        case high, medium, low
    }

    var isNew: Bool { match == nil }

    var macros: Macros {
        (match?.macros ?? estimate) * servings
    }

    @MainActor
    init(_ item: ServerAPI.PlateItem, store: FoodStore) {
        name = item.name
        estimate = item.estimate
        portion = item.portion
        confidence = Confidence(rawValue: item.confidence) ?? .low

        if let id = item.foodId, let food = store.food(withID: id) {
            match = food
            servings = Self.rounded(item.servings)
        } else if let food = store.food(named: item.name) {
            // The model didn't pick it, but the name is already in the catalog.
            match = food
            servings = Self.rounded(food.cal > 0 ? item.cal / food.cal : 1)
        } else {
            match = nil
            servings = 1
        }
    }

    /// Quarter servings, at least a quarter.
    static func rounded(_ servings: Double) -> Double {
        guard servings.isFinite, servings > 0 else { return 1 }
        return max(0.25, (servings * 4).rounded() / 4)
    }
}
