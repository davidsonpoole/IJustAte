//
//  FoodPickerView.swift
//  IJustAte
//

import SwiftUI

/// Search the catalog and tap foods to log them. Stays open so a whole meal
/// can be added in one go.
struct FoodPickerView: View {
    let day: Date

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var lastLogged: String?
    @State private var logCount = 0
    @State private var newFoodName: NewFoodName?
    @State private var foodToDelete: FoodEntity?

    @FetchRequest(sortDescriptors: FoodEntity.byName, animation: .default)
    private var foods: FetchedResults<FoodEntity>

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    browseSections
                } else {
                    searchSections
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
            .navigationTitle(day.isToday ? "Add Food" : "Add to \(day.dayTitle)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Food", systemImage: "plus") {
                        newFoodName = NewFoodName(name: search)
                    }
                }
            }
            .overlay(alignment: .bottom) { loggedToast }
            .sensoryFeedback(.success, trigger: logCount)
            .sheet(item: $newFoodName) { item in
                NavigationStack {
                    NewFoodView(initialName: item.name, day: day)
                }
            }
            .confirmationDialog(
                "Delete \(foodToDelete?.name ?? "food")?",
                isPresented: Binding(get: { foodToDelete != nil }, set: { if !$0 { foodToDelete = nil } }),
                titleVisibility: .visible,
                presenting: foodToDelete
            ) { food in
                Button("Delete Food", role: .destructive) {
                    FoodStore.shared.delete(food)
                }
            } message: { food in
                if food.timesLogged > 0 {
                    Text("It's in your log \(food.timesLogged) times. Those entries will be removed too.")
                }
            }
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var browseSections: some View {
        let recent = FoodStore.shared.recentFoods(limit: 8)
        if !recent.isEmpty {
            Section("Recent") {
                ForEach(recent, id: \.objectID, content: row)
            }
        }
        let mine = foods.filter(\.local)
        if !mine.isEmpty {
            Section("My Foods") {
                ForEach(mine, id: \.objectID, content: row)
            }
        }
        Section("Catalog") {
            ForEach(foods.filter { !$0.local }, id: \.objectID, content: row)
        }
    }

    @ViewBuilder
    private var searchSections: some View {
        let results = FoodStore.shared.searchFoods(search)
        if !results.isEmpty {
            Section {
                ForEach(results, id: \.objectID, content: row)
            }
        }
        Section {
            Button("Create “\(search.trimmingCharacters(in: .whitespaces))”", systemImage: "plus.circle") {
                newFoodName = NewFoodName(name: search)
            }
        }
    }

    private func row(_ food: FoodEntity) -> some View {
        Button {
            FoodStore.shared.log(food, on: day)
            lastLogged = food.name
            logCount += 1
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name)
                        .foregroundStyle(.primary)
                    Text("\(food.cal.caloriesText) cal · \(food.car.macroText)C · \(food.pro.macroText)P · \(food.fat.macroText)F")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.tint)
                    .imageScale(.large)
            }
        }
        .swipeActions {
            if food.local {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    foodToDelete = food
                }
            }
        }
    }

    @ViewBuilder
    private var loggedToast: some View {
        if let lastLogged {
            Label("Added \(lastLogged)", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(logCount)
                .task(id: logCount) {
                    try? await Task.sleep(for: .seconds(1.5))
                    withAnimation { self.lastLogged = nil }
                }
        }
    }
}

private struct NewFoodName: Identifiable {
    let id = UUID()
    let name: String
}

#Preview {
    FoodPickerView(day: .now)
        .environment(\.managedObjectContext, Persistence.preview.viewContext)
}
