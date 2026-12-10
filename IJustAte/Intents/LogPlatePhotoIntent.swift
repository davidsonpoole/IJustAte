//
//  LogPlatePhotoIntent.swift
//  IJustAte
//

import AppIntents

/// "Snap my plate in IJustAte": opens the app straight to the camera.
struct LogPlatePhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Plate Photo"
    static let description = IntentDescription("Opens the camera to log a meal from a photo.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.openCamera()
        return .result()
    }
}
