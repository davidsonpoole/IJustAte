//
//  Persistence.swift
//  IJustAte
//

import CoreData

/// The Core Data stack. One instance serves the app and its App Intents, which
/// run in the app's own process.
final class Persistence {
    static let shared = Persistence()

    let container: NSPersistentContainer

    var viewContext: NSManagedObjectContext { container.viewContext }

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "IJustAte")

        let description = inMemory
            ? NSPersistentStoreDescription(url: URL(fileURLWithPath: "/dev/null"))
            : NSPersistentStoreDescription(url: Self.storeURL)
        // History tracking was turned on for the old Siri extension. It stays on:
        // opening a store that has history without it makes Core Data load the
        // store read-only.
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]

        container.loadPersistentStores { _, error in
            if let error {
                fatalError("Couldn't load the food database: \(error)")
            }
        }

        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.automaticallyMergesChangesFromParent = true

        if !inMemory {
            purgeOldHistory()
        }
    }

    /// The store lives in the app group container, where earlier versions put
    /// it, so existing logs carry over.
    private static var storeURL: URL {
        guard let directory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.davidsonpoole.ijustate"
        ) else {
            fatalError("App group container is unavailable. Check the app group entitlement.")
        }
        return directory.appendingPathComponent("IJustAte.sqlite")
    }

    /// Nothing reads persistent history any more, so keep it from growing.
    private func purgeOldHistory() {
        container.performBackgroundTask { context in
            let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
            _ = try? context.execute(NSPersistentHistoryChangeRequest.deleteHistory(before: cutoff))
        }
    }
}

extension NSManagedObjectContext {
    func saveIfChanged() {
        guard hasChanges else { return }
        do {
            try save()
        } catch {
            print("Core Data save failed: \(error)")
            rollback()
        }
    }
}

// MARK: - Previews

extension Persistence {
    @MainActor
    static let preview: Persistence = {
        let persistence = Persistence(inMemory: true)
        let context = persistence.viewContext
        let samples: [(String, Double, Double, Double, Double)] = [
            ("Oatmeal", 150, 27, 5, 3),
            ("Banana", 105, 27, 1.3, 0.4),
            ("Grilled Chicken Breast", 280, 0, 53, 6),
            ("White Rice", 205, 45, 4.3, 0.4),
            ("Mom's Chili", 320, 22, 24, 14),
        ]
        var foods: [FoodEntity] = []
        for (index, sample) in samples.enumerated() {
            let food = FoodEntity(context: context)
            food.id = Int32(index + 1)
            food.name = sample.0
            food.cal = sample.1
            food.car = sample.2
            food.pro = sample.3
            food.fat = sample.4
            food.local = index == 4
            foods.append(food)
        }
        let log = LogEntity(context: context)
        log.timestamp = Date()
        for (food, servings) in zip(foods.prefix(4), [1.0, 1.0, 1.5, 2.0]) {
            let entry = LoggedFoodEntity(context: context)
            entry.timestamp = Date()
            entry.food = food
            entry.servings = servings
            entry.log = log
        }
        try? context.save()
        return persistence
    }()
}
