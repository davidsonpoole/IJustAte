//
//  LogEntity.swift
//  IJustAte
//

import CoreData

/// One day's log.
@objc(LogEntity)
public class LogEntity: NSManagedObject, Identifiable {
    @NSManaged public var timestamp: Date
    @NSManaged public var foods: NSSet?
}

extension LogEntity {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<LogEntity> {
        NSFetchRequest<LogEntity>(entityName: "LogEntity")
    }

    static func predicate(forDay day: Date) -> NSPredicate {
        let range = day.dayRange
        return NSPredicate(format: "timestamp >= %@ AND timestamp < %@",
                           range.lowerBound as NSDate, range.upperBound as NSDate)
    }
}
