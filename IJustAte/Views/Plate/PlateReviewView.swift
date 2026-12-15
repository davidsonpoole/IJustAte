//
//  PlateReviewView.swift
//  IJustAte
//

import SwiftUI

/// Sends a plate photo for analysis, then lets the user check each item
/// before anything is logged.
struct PlateReviewView: View {
    let image: UIImage
    let day: Date

    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .analyzing
    @State private var drafts: [PlateDraft] = []
    @State private var note = ""
    /// `.task` re-runs whenever this screen reappears, e.g. on coming back from
    /// an item's editor. Analyse only once, or the edits would be thrown away.
    @State private var analyzedOnce = false

    private enum Phase: Equatable {
        case analyzing
        case failed(String)
        case ready
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .listRowInsets(EdgeInsets())
                }

                switch phase {
                case .analyzing:
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking at your plate…")
                                .foregroundStyle(.secondary)
                        }
                    }

                case .failed(let message):
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                        Button("Try Again") { Task { await analyze() } }
                    }

                case .ready:
                    itemSections
                    noteSection
                }
            }
            .navigationTitle("Your Plate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(logButtonTitle, action: logSelected)
                        .disabled(phase != .ready || selectedCount == 0)
                }
            }
            .task {
                guard !analyzedOnce else { return }
                analyzedOnce = true
                await analyze()
            }
        }
        .interactiveDismissDisabled(phase == .ready && selectedCount > 0)
    }

    // MARK: Sections

    @ViewBuilder
    private var itemSections: some View {
        if drafts.isEmpty {
            Section {
                Text("No food found in this photo.")
                    .foregroundStyle(.secondary)
            }
        } else {
            Section {
                ForEach($drafts) { $draft in
                    NavigationLink {
                        PlateDraftEditor(draft: $draft)
                    } label: {
                        PlateDraftRow(draft: $draft)
                    }
                }
            } footer: {
                Text("Estimated from the photo. Tap an item to fix the food or the amount.")
            }

            Section {
                MacroSummaryView(totals: drafts.filter(\.included).map(\.macros).total)
            } header: {
                Text("Selected")
            }
        }
    }

    private var noteSection: some View {
        Section {
            TextField("e.g. cooked in butter, 2 eggs not 1", text: $note, axis: .vertical)
            Button("Look Again") { Task { await analyze() } }
                .disabled(note.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text("Something off?")
        } footer: {
            Text("Add what the photo doesn't show and it will be re-estimated.")
        }
    }

    // MARK: Actions

    private var selectedCount: Int {
        drafts.filter(\.included).count
    }

    private var logButtonTitle: String {
        selectedCount > 1 ? "Log \(selectedCount)" : "Log"
    }

    private func analyze() async {
        phase = .analyzing
        let store = FoodStore.shared
        let catalog = store.allFoods().map { ServerAPI.FoodPayload($0) }
        guard let jpeg = image.jpegForUpload() else {
            phase = .failed("Couldn't read that photo.")
            return
        }
        do {
            let items = try await ServerAPI.analyzePlate(jpeg: jpeg, catalog: catalog, note: note)
            drafts = items.map { PlateDraft($0, store: store) }
            phase = .ready
        } catch is CancellationError {
            // Don't leave the screen stuck on "Looking at your plate…".
            phase = drafts.isEmpty ? .failed("The analysis was interrupted.") : .ready
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func logSelected() {
        let store = FoodStore.shared
        for draft in drafts where draft.included {
            let food = draft.match
                ?? store.food(named: draft.name)
                // Photo estimates stay on this phone rather than going to the
                // server's approval queue.
                ?? store.createFood(name: draft.name, macros: draft.estimate, submitToServer: false)
            store.log(food, servings: draft.servings, on: day)
        }
        dismiss()
    }
}

// MARK: - Row

private struct PlateDraftRow: View {
    @Binding var draft: PlateDraft

    var body: some View {
        HStack(spacing: 12) {
            Button {
                draft.included.toggle()
            } label: {
                Image(systemName: draft.included ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(draft.included ? Color.accentColor : .secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(draft.included ? "Included" : "Not included")

            VStack(alignment: .leading, spacing: 3) {
                Text(draft.match?.name ?? draft.name)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if draft.confidence == .low {
                    Label("Low confidence", systemImage: "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            Text(draft.macros.cal.caloriesText)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .opacity(draft.included ? 1 : 0.5)
    }

    private var detail: String {
        if draft.isNew {
            return draft.portion.isEmpty ? "New food" : "New food · \(draft.portion)"
        }
        return draft.servings.servingsText
    }
}

// MARK: - Editor

/// Fix one detected item: which food it is, how much, and for a new food,
/// its name and numbers.
private struct PlateDraftEditor: View {
    @Binding var draft: PlateDraft
    @State private var choosingFood = false

    var body: some View {
        Form {
            Section {
                Toggle("Include", isOn: $draft.included)
            }

            Section {
                if let match = draft.match {
                    LabeledContent("Food", value: match.name)
                    Button("Save as a New Food Instead") {
                        draft.match = nil
                        draft.servings = 1
                    }
                } else {
                    TextField("Name", text: $draft.name)
                        .textInputAutocapitalization(.words)
                }
                Button("Choose a Food from My List") { choosingFood = true }
            } header: {
                Text(draft.isNew ? "New food" : "Matched food")
            } footer: {
                if !draft.portion.isEmpty {
                    Text("Looks like \(draft.portion).")
                }
            }

            Section {
                Stepper(value: $draft.servings, in: 0.25...50, step: 0.25) {
                    Text(draft.servings.servingsText)
                        .monospacedDigit()
                }
            }

            if draft.isNew {
                Section("One serving (the portion in the photo)") {
                    macroField("Calories", value: $draft.estimate.cal, unit: "cal")
                    macroField("Carbs", value: $draft.estimate.car, unit: "g")
                    macroField("Protein", value: $draft.estimate.pro, unit: "g")
                    macroField("Fat", value: $draft.estimate.fat, unit: "g")
                }
            } else {
                Section("Total") {
                    MacroRows(macros: draft.macros)
                }
            }
        }
        .navigationTitle(draft.match?.name ?? draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $choosingFood) {
            FoodChooser { food in
                if draft.isNew, food.cal > 0 {
                    draft.servings = PlateDraft.rounded(draft.estimate.cal / food.cal)
                }
                draft.match = food
                choosingFood = false
            }
        }
    }

    private func macroField(_ label: String, value: Binding<Double>, unit: String) -> some View {
        LabeledContent(label) {
            HStack(spacing: 4) {
                TextField("0", value: value, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(unit)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Pick any catalog food.
private struct FoodChooser: View {
    var onChoose: (FoodEntity) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @FetchRequest(sortDescriptors: FoodEntity.byName) private var foods: FetchedResults<FoodEntity>

    var body: some View {
        NavigationStack {
            List(results, id: \.objectID) { food in
                Button {
                    onChoose(food)
                } label: {
                    LabeledContent(food.name, value: "\(food.cal.caloriesText) cal")
                        .foregroundStyle(.primary)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Choose Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var results: [FoodEntity] {
        search.isEmpty ? Array(foods) : FoodStore.shared.searchFoods(search)
    }
}
