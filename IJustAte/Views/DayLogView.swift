//
//  DayLogView.swift
//  IJustAte
//

import AppIntents
import SwiftUI

/// One day's totals and entries.
struct DayLogView: View {
    let day: Date

    @FetchRequest private var entries: FetchedResults<LoggedFoodEntity>
    @AppStorage("showSiriTip") private var showSiriTip = true

    init(day: Date) {
        self.day = day
        _entries = FetchRequest(fetchRequest: LoggedFoodEntity.fetchRequest(forDay: day), animation: .default)
    }

    var body: some View {
        List {
            Section {
                MacroSummaryView(totals: entries.map(\.macros).total)
            }

            if day.isToday && showSiriTip {
                SiriTipView(intent: LogFoodIntent(), isVisible: $showSiriTip)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if entries.isEmpty {
                ContentUnavailableView(
                    "Nothing logged",
                    systemImage: "fork.knife",
                    description: Text("Snap a photo of your plate or add a food.")
                )
                .listRowBackground(Color.clear)
            } else {
                Section("Logged") {
                    ForEach(entries) { entry in
                        NavigationLink {
                            EntryDetailView(entry: entry)
                        } label: {
                            LoggedFoodRow(entry: entry)
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { entries[$0] }.forEach { FoodStore.shared.delete($0) }
                    }
                }
            }
        }
    }
}

struct LoggedFoodRow: View {
    @ObservedObject var entry: LoggedFoodEntity

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                if entry.servings != 1 {
                    Text(entry.servings.servingsText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(entry.macros.cal.caloriesText)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack {
        DayLogView(day: .now)
            .navigationTitle("Today")
    }
    .environment(\.managedObjectContext, Persistence.preview.viewContext)
}
