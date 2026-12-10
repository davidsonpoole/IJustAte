//
//  LogFoodIntent.swift
//  IJustAte
//

import AppIntents

/// "Log oatmeal in IJustAte". Runs without opening the app.
struct LogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Food"
    static let description = IntentDescription("Adds a food from your catalog to today's log.")

    @Parameter(title: "Food", requestValueDialog: "What did you eat?")
    var food: FoodAppEntity

    @Parameter(title: "Servings", default: 1.0)
    var servings: Double

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$servings) servings of \(\.$food)")
    }

    init() {}

    init(food: FoodAppEntity, servings: Double = 1) {
        self.food = food
        self.servings = servings
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = FoodStore.shared
        guard let entity = store.food(withID: Int32(clamping: food.id)) else {
            throw LogFoodError.foodMissing(food.name)
        }
        let amount = FoodStore.clampServings(servings)
        store.log(entity, servings: amount)

        let total = store.totals(on: .now).cal.caloriesText
        let what = amount == 1 ? entity.name : "\(amount.servingsText) of \(entity.name)"
        return .result(dialog: "Logged \(what). You're at \(total) calories today.")
    }
}

enum LogFoodError: Error, CustomLocalizedStringResourceConvertible {
    case foodMissing(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .foodMissing(let name):
            return "\(name) isn't in your food list any more."
        }
    }
}
