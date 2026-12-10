//
//  FoodEntity.swift
//  IJustAte
//

import CoreData

/// A food in the catalog. Macros are per serving.
///
/// `local` foods were created on this phone. The rest are synced from
/// ijustate-server, keyed by the server's id.
public class FoodEntity: NSManagedObject, Identifiable {
    @NSManaged public var id: Int32
    @NSManaged public var name: String
    @NSManaged public var cal: Double
    @NSManaged public var car: Double
    @NSManaged public var pro: Double
    @NSManaged public var fat: Double
    @NSManaged public var local: Bool
    @NSManaged public var loggedFoods: NSSet?

    var macros: Macros {
        Macros(cal: cal, car: car, pro: pro, fat: fat)
    }

    func setMacros(_ macros: Macros) {
        cal = macros.cal
        car = macros.car
        pro = macros.pro
        fat = macros.fat
    }

    var timesLogged: Int { loggedFoods?.count ?? 0 }
}

extension FoodEntity {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<FoodEntity> {
        NSFetchRequest<FoodEntity>(entityName: "FoodEntity")
    }

    static var byName: [NSSortDescriptor] {
        [NSSortDescriptor(key: "name", ascending: true,
                          selector: #selector(NSString.localizedCaseInsensitiveCompare(_:)))]
    }
}
