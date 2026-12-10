//
//  MacroSummaryView.swift
//  IJustAte
//

import SwiftUI

/// Calories, macro grams, and a bar showing where the calories come from.
struct MacroSummaryView: View {
    let totals: Macros

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(totals.cal.caloriesText)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("calories")
                    .foregroundStyle(.secondary)
            }

            CalorieSplitBar(totals: totals)

            HStack {
                MacroStat(label: "Carbs", grams: totals.car, color: .carbs)
                MacroStat(label: "Protein", grams: totals.pro, color: .protein)
                MacroStat(label: "Fat", grams: totals.fat, color: .fat)
            }
        }
        .padding(.vertical, 6)
        .animation(.default, value: totals)
    }
}

private struct MacroStat: View {
    let label: String
    let grams: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(grams.macroText) g")
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Share of calories from carbs, protein and fat (4, 4 and 9 cal per gram).
private struct CalorieSplitBar: View {
    let totals: Macros

    var body: some View {
        let parts: [(Double, Color)] = [
            (totals.car * 4, .carbs),
            (totals.pro * 4, .protein),
            (totals.fat * 9, .fat),
        ]
        let sum = parts.reduce(0) { $0 + $1.0 }

        GeometryReader { geometry in
            HStack(spacing: 2) {
                if sum > 0 {
                    ForEach(parts.indices, id: \.self) { index in
                        let share = parts[index].0 / sum
                        if share > 0 {
                            parts[index].1
                                .frame(width: max(0, (geometry.size.width - 4) * share))
                        }
                    }
                } else {
                    Color.secondary.opacity(0.2)
                }
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
    }
}

extension Color {
    static let carbs = Color.orange
    static let protein = Color.pink
    static let fat = Color.teal
}

#Preview {
    List {
        MacroSummaryView(totals: Macros(cal: 1240, car: 140, pro: 85, fat: 38))
        MacroSummaryView(totals: .zero)
    }
}
