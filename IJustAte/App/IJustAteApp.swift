//
//  IJustAteApp.swift
//  IJustAte
//

import SwiftUI

@main
struct IJustAteApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var router = AppRouter.shared

    init() {
        IJustAteShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(\.managedObjectContext, Persistence.shared.viewContext)
                .environmentObject(router)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await CatalogSync.shared.sync() }
            }
        }
    }
}

/// Lets Siri ask the UI to do something when it opens the app.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published var cameraRequested = false

    func openCamera() {
        cameraRequested = true
    }
}
