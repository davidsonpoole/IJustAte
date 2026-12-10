//
//  LoggedFoodEntity.swift
//  IJustAte
//

import CoreData

/// One entry in a day's log: a food and how many servings of it.
@objc(LoggedFoodEntity)
public class LoggedFoodEntity: NSManagedObject, Identifiable {
    @NSManaged public var timestamp: Date
    @NSManaged public var servings: Double
    @NSManaged public var food: FoodEntity?
    @NSManaged public var log: LogEntity

    var macros: Macros {
        (food?.macros ?? .zero) * servings
    }

    var name: String { food?.name ?? "Deleted food" }
}

extension LoggedFoodEntity {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<LoggedFoodEntity> {
        NSFetchRequest<LoggedFoodEntity>(entityName: "LoggedFoodEntity")
    }

    static func fetchRequest(forDay day: Date) -> NSFetchRequest<LoggedFoodEntity> {
        let request = fetchRequest()
        let range = day.dayRange
        request.predicate = NSPredicate(format: "log.timestamp >= %@ AND log.timestamp < %@",
                                        range.lowerBound as NSDate, range.upperBound as NSDate)
        request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: true)]
        return request
    }
}
