//
//  FoodAppEntity.swift
//  IJustAte
//

import AppIntents

/// A catalog food as Siri and Shortcuts see it.
struct FoodAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Food"
    static let defaultQuery = FoodQuery()

    let id: Int
    let name: String
    let calories: Double

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(calories.caloriesText) cal per serving")
    }

    @MainActor
    init(_ food: FoodEntity) {
        id = Int(food.id)
        name = food.name
        calories = food.cal
    }
}

struct FoodQuery: EntityStringQuery {
    /// Foods Siri can hear inside a phrase like "Log oatmeal in IJustAte".
    /// Most-logged first; any food can still be logged by answering "What did
    /// you eat?", which goes through entities(matching:).
    @MainActor
    func suggestedEntities() async throws -> [FoodAppEntity] {
        let store = FoodStore.shared
        let recent = store.recentFoods(limit: 50)
        let recentIDs = Set(recent.map(\.objectID))
        let rest = store.allFoods()
            .filter { !recentIDs.contains($0.objectID) }
            .sorted { $0.timesLogged > $1.timesLogged }
        return (recent + rest).prefix(250).map(FoodAppEntity.init)
    }

    @MainActor
    func entities(for identifiers: [Int]) async throws -> [FoodAppEntity] {
        identifiers.compactMap { FoodStore.shared.food(withID: Int32(clamping: $0)) }.map(FoodAppEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [FoodAppEntity] {
        FoodStore.shared.searchFoods(string).prefix(10).map(FoodAppEntity.init)
    }
}
