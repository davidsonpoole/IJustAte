//
//  IJustAteShortcuts.swift
//  IJustAte
//

import AppIntents

/// Siri phrases that work as soon as the app is installed, with no setup in
/// the Shortcuts app. Every phrase has to contain the app's name.
struct IJustAteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogFoodIntent(),
            phrases: [
                "Log \(\.$food) in \(.applicationName)",
                "Add \(\.$food) to \(.applicationName)",
                "\(.applicationName) \(\.$food)",
                "Log food in \(.applicationName)",
                "Add food to \(.applicationName)",
            ],
            shortTitle: "Log Food",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: LogPlatePhotoIntent(),
            phrases: [
                "Snap my plate in \(.applicationName)",
                "Photo my meal in \(.applicationName)",
                "Log a photo in \(.applicationName)",
            ],
            shortTitle: "Photo of Plate",
            systemImageName: "camera"
        )
    }
}
