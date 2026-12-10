//
//  FoodStore.swift
//  IJustAte
//

import AppIntents
import CoreData

/// Every write to the food database goes through here, whether it comes from a
/// screen, Siri, a photo, or a catalog sync. Views read with @FetchRequest and
/// update on their own.
@MainActor
final class FoodStore {
    static let shared = FoodStore()

    /// Local foods get ids from here up, clear of the server's ids.
    private static let firstLocalID: Int32 = 10_000

    let context: NSManagedObjectContext

    init(persistence: Persistence = .shared) {
        context = persistence.viewContext
    }

    // MARK: Logging

    @discardableResult
    func log(_ food: FoodEntity, servings: Double = 1, on day: Date = .now) -> LoggedFoodEntity {
        let entry = LoggedFoodEntity(context: context)
        entry.food = food
        entry.servings = Self.clampServings(servings)
        // Today: now. A past day: noon, so it sorts sensibly and stays in that day.
        entry.timestamp = day.isToday ? .now : day.dayRange.lowerBound.addingTimeInterval(12 * 3600)
        entry.log = log(for: day)
        context.saveIfChanged()
        return entry
    }

    func setServings(_ servings: Double, for entry: LoggedFoodEntity) {
        entry.servings = Self.clampServings(servings)
        context.saveIfChanged()
    }

    func delete(_ entry: LoggedFoodEntity) {
        let log = entry.log
        context.delete(entry)
        if (log.foods?.count ?? 0) <= 1 {
            context.delete(log)
        }
        context.saveIfChanged()
    }

    func totals(on day: Date) -> Macros {
        let entries = (try? context.fetch(LoggedFoodEntity.fetchRequest(forDay: day))) ?? []
        return entries.map(\.macros).total
    }

    private func log(for day: Date) -> LogEntity {
        let request = LogEntity.fetchRequest()
        request.predicate = LogEntity.predicate(forDay: day)
        request.fetchLimit = 1
        if let existing = try? context.fetch(request).first {
            return existing
        }
        let log = LogEntity(context: context)
        log.timestamp = day.dayRange.lowerBound.addingTimeInterval(12 * 3600)
        return log
    }

    nonisolated static func clampServings(_ servings: Double) -> Double {
        guard servings.isFinite, servings > 0 else { return 1 }
        return min(servings, 50)
    }

    // MARK: Catalog

    func food(withID id: Int32) -> FoodEntity? {
        let request = FoodEntity.fetchRequest()
        request.predicate = NSPredicate(format: "id == %d", id)
        request.fetchLimit = 1
        return try? context.fetch(request).first
    }

    func allFoods() -> [FoodEntity] {
        let request = FoodEntity.fetchRequest()
        request.sortDescriptors = FoodEntity.byName
        return (try? context.fetch(request)) ?? []
    }

    /// Foods logged most recently first, one row per food.
    func recentFoods(limit: Int) -> [FoodEntity] {
        let request = LoggedFoodEntity.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
        request.fetchLimit = 200
        var seen = Set<NSManagedObjectID>()
        var foods: [FoodEntity] = []
        for entry in (try? context.fetch(request)) ?? [] {
            guard let food = entry.food, seen.insert(food.objectID).inserted else { continue }
            foods.append(food)
            if foods.count == limit { break }
        }
        return foods
    }

    /// Catalog search for Siri and the food picker, best match first. Tolerates
    /// "a banana", "bananas", and different casing.
    func searchFoods(_ text: String) -> [FoodEntity] {
        let query = Self.normalized(text)
        guard !query.isEmpty else { return [] }
        let scored = allFoods().compactMap { food -> (FoodEntity, Int)? in
            let name = Self.normalized(food.name)
            if name == query { return (food, 0) }
            if name.hasPrefix(query) { return (food, 1) }
            if name.contains(query) { return (food, 2) }
            if query.contains(name) { return (food, 3) }
            return nil
        }
        return scored
            .sorted { ($0.1, -$0.0.timesLogged) < ($1.1, -$1.0.timesLogged) }
            .map(\.0)
    }

    /// The catalog food with this name, ignoring case, articles and plurals.
    func food(named name: String) -> FoodEntity? {
        let target = Self.normalized(name)
        return allFoods().first { Self.normalized($0.name) == target }
    }

    @discardableResult
    func createFood(name: String, macros: Macros, submitToServer: Bool) -> FoodEntity {
        let food = FoodEntity(context: context)
        food.id = nextLocalID()
        food.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        food.setMacros(macros)
        food.local = true
        context.saveIfChanged()

        if submitToServer {
            let submission = ServerAPI.FoodPayload(food)
            Task.detached { await ServerAPI.submit(submission) }
        }
        refreshSiriPhrases()
        return food
    }

    /// Local foods only. Their log entries go with them.
    func delete(_ food: FoodEntity) {
        guard food.local else { return }
        context.delete(food)
        context.saveIfChanged()
        refreshSiriPhrases()
    }

    func nextLocalID() -> Int32 {
        let request = FoodEntity.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "id", ascending: false)]
        request.fetchLimit = 1
        let highest = (try? context.fetch(request).first?.id) ?? 0
        return max(Self.firstLocalID, highest + 1)
    }

    /// Siri only recognises a food spoken inside a shortcut phrase ("Log oatmeal
    /// in IJustAte") if it was handed over beforehand. Call after the catalog changes.
    func refreshSiriPhrases() {
        IJustAteShortcuts.updateAppShortcutParameters()
    }

    nonisolated static func normalized(_ text: String) -> String {
        var words = text
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        if let first = words.first, ["a", "an", "some", "the", "my"].contains(first), words.count > 1 {
            words.removeFirst()
        }
        if var last = words.last, last.count > 3 {
            if last.hasSuffix("ies") {
                last = String(last.dropLast(3)) + "y"
            } else if last.hasSuffix("es"), ["ches", "shes", "toes", "sses"].contains(where: last.hasSuffix) {
                last = String(last.dropLast(2))
            } else if last.hasSuffix("s"), !last.hasSuffix("ss") {
                last = String(last.dropLast())
            }
            words[words.count - 1] = last
        }
        return words.joined(separator: " ")
    }
}
