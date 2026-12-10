//
//  EntryDetailView.swift
//  IJustAte
//

import SwiftUI

/// One logged food: change the servings, see the numbers, or remove it.
struct EntryDetailView: View {
    @ObservedObject var entry: LoggedFoodEntity
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                Stepper(value: servings, in: 0.25...50, step: 0.25) {
                    Text(entry.servings.servingsText)
                        .monospacedDigit()
                }
            }

            Section("This entry") {
                MacroRows(macros: entry.macros)
            }

            if let food = entry.food, entry.servings != 1 {
                Section("Per serving") {
                    MacroRows(macros: food.macros)
                }
            }

            Section {
                Button("Remove from Log", role: .destructive) {
                    FoodStore.shared.delete(entry)
                    dismiss()
                }
            }
        }
        .navigationTitle(entry.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var servings: Binding<Double> {
        Binding(
            get: { entry.servings },
            set: { FoodStore.shared.setServings($0, for: entry) }
        )
    }
}

struct MacroRows: View {
    let macros: Macros

    var body: some View {
        LabeledContent("Calories", value: macros.cal.caloriesText)
        LabeledContent("Carbs", value: "\(macros.car.macroText) g")
        LabeledContent("Protein", value: "\(macros.pro.macroText) g")
        LabeledContent("Fat", value: "\(macros.fat.macroText) g")
    }
}
