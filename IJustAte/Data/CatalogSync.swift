//
//  CatalogSync.swift
//  IJustAte
//

import CoreData

/// Pulls approved foods from ijustate-server into the local catalog.
///
/// The server is asked only for foods changed since the last timestamp it
/// sent. A `reset` response holds the whole catalog: global foods missing from
/// it are removed, unless they appear in a log, in which case they stay so the
/// history keeps its numbers.
@MainActor
final class CatalogSync {
    static let shared = CatalogSync()

    private let store: FoodStore
    private let defaults: UserDefaults
    private var inFlight: Task<Void, Never>?

    private static let timestampKey = "lastTimestamp"

    init(store: FoodStore = .shared, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
    }

    /// Safe to call often: overlapping calls share one request.
    func sync() async {
        if let inFlight {
            return await inFlight.value
        }
        let task = Task { await run() }
        inFlight = task
        await task.value
        inFlight = nil
    }

    private func run() async {
        // No global foods means a fresh install or a lost catalog: ask for everything.
        let since = hasGlobalFoods() ? defaults.string(forKey: Self.timestampKey) : nil
        do {
            let update = try await ServerAPI.fetchCatalog(since: since)
            apply(update)
        } catch {
            print("Catalog sync failed: \(error.localizedDescription)")
        }
    }

    func apply(_ update: ServerAPI.CatalogUpdate) {
        let context = store.context
        for incoming in update.foods {
            upsert(incoming, in: context)
        }
        // An empty reset would wipe the catalog with nothing to replace it.
        if update.reset && !update.foods.isEmpty {
            removeGlobalFoods(notIn: Set(update.foods.map(\.id)), in: context)
        }
        context.saveIfChanged()
        defaults.set(update.timestamp, forKey: Self.timestampKey)
        if !update.foods.isEmpty {
            store.refreshSiriPhrases()
        }
    }

    private func upsert(_ incoming: ServerAPI.FoodPayload, in context: NSManagedObjectContext) {
        var food = store.food(withID: incoming.id)

        // Local ids start at 10,000. If the server's ids ever reach that range,
        // move the local food aside rather than overwrite it.
        if let existing = food, existing.local {
            existing.id = store.nextLocalID()
            food = nil
        }

        let global = food ?? FoodEntity(context: context)
        global.id = incoming.id
        global.name = incoming.name
        global.setMacros(incoming.macros)
        global.local = false

        // A local food with the same name was approved on the server: point its
        // log entries at the global copy and drop the local one.
        let request = FoodEntity.fetchRequest()
        request.predicate = NSPredicate(format: "local == YES AND name ==[c] %@", incoming.name)
        for duplicate in (try? context.fetch(request)) ?? [] where duplicate != global {
            let entries = duplicate.loggedFoods?.allObjects as? [LoggedFoodEntity] ?? []
            for entry in entries {
                entry.food = global
            }
            context.delete(duplicate)
        }
    }

    private func removeGlobalFoods(notIn keep: Set<Int32>, in context: NSManagedObjectContext) {
        let request = FoodEntity.fetchRequest()
        request.predicate = NSPredicate(format: "local == NO")
        for food in (try? context.fetch(request)) ?? [] where !keep.contains(food.id) && food.timesLogged == 0 {
            context.delete(food)
        }
    }

    private func hasGlobalFoods() -> Bool {
        let request = FoodEntity.fetchRequest()
        request.predicate = NSPredicate(format: "local == NO")
        return ((try? store.context.count(for: request)) ?? 0) > 0
    }
}
