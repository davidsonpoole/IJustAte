//
//  NewFoodView.swift
//  IJustAte
//

import SwiftUI

/// Add a food to the catalog, and usually log it at the same time.
struct NewFoodView: View {
    let day: Date

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var cal = ""
    @State private var car = ""
    @State private var pro = ""
    @State private var fat = ""
    @State private var logNow = true
    @State private var share = true
    @FocusState private var focused: Field?

    private enum Field { case name, cal, car, pro, fat }

    init(initialName: String = "", day: Date) {
        self.day = day
        _name = State(initialValue: initialName.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                    .focused($focused, equals: .name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.next)
                    .onSubmit { focused = .cal }
            }

            Section("Per serving") {
                numberField("Calories", text: $cal, unit: "cal", field: .cal)
                numberField("Carbs", text: $car, unit: "g", field: .car)
                numberField("Protein", text: $pro, unit: "g", field: .pro)
                numberField("Fat", text: $fat, unit: "g", field: .fat)
            }

            Section {
                Toggle("Add to \(day.isToday ? "today's" : day.dayTitle + "'s") log", isOn: $logNow)
                Toggle("Share with the catalog", isOn: $share)
            } footer: {
                Text("Shared foods go to your server for approval, then appear in the catalog on every device.")
            }
        }
        .navigationTitle("New Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(macros == nil)
            }
        }
        .onAppear { focused = name.isEmpty ? .name : .cal }
    }

    private func numberField(_ label: String, text: Binding<String>, unit: String, field: Field) -> some View {
        LabeledContent(label) {
            HStack(spacing: 4) {
                TextField("0", text: text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focused, equals: field)
                Text(unit)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// nil until the form is valid: a name, calories, and no negative or
    /// unreadable numbers. Blank macro fields count as 0.
    private var macros: Macros? {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty,
              let cal = Self.number(cal), !self.cal.isEmpty,
              let car = Self.number(car), let pro = Self.number(pro), let fat = Self.number(fat)
        else { return nil }
        return Macros(cal: cal, car: car, pro: pro, fat: fat)
    }

    private static func number(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if trimmed.isEmpty { return 0 }
        guard let value = Double(trimmed), value >= 0, value.isFinite else { return nil }
        return value
    }

    private func save() {
        guard let macros else { return }
        let store = FoodStore.shared
        let food = store.createFood(name: name, macros: macros, submitToServer: share)
        if logNow {
            store.log(food, on: day)
        }
        dismiss()
    }
}

#Preview {
    NavigationStack {
        NewFoodView(initialName: "Overnight oats", day: .now)
    }
    .environment(\.managedObjectContext, Persistence.preview.viewContext)
}
