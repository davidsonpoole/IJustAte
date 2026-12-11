//
//  HomeView.swift
//  IJustAte
//

import PhotosUI
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var router: AppRouter

    @State private var day = Date()
    @State private var showingFoodPicker = false
    @State private var showingCamera = false
    @State private var showingLibrary = false
    @State private var libraryItem: PhotosPickerItem?
    /// Held while the camera dismisses, then handed to the review sheet.
    @State private var pendingPhoto: UIImage?
    @State private var plate: PlatePhoto?

    var body: some View {
        NavigationStack {
            DayLogView(day: day)
                .navigationTitle(day.dayTitle)
                .toolbar { dayNavigation }
                .safeAreaInset(edge: .bottom) { actionBar }
        }
        .sheet(isPresented: $showingFoodPicker) {
            FoodPickerView(day: day)
        }
        .fullScreenCover(isPresented: $showingCamera, onDismiss: {
            if let photo = pendingPhoto {
                plate = PlatePhoto(image: photo)
                pendingPhoto = nil
            }
        }) {
            CameraPicker { photo in
                pendingPhoto = photo
                showingCamera = false
            }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showingLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            libraryItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    plate = PlatePhoto(image: image)
                }
            }
        }
        .sheet(item: $plate) { photo in
            PlateReviewView(image: photo.image, day: day)
        }
        .task(id: router.cameraRequested) {
            guard router.cameraRequested else { return }
            router.cameraRequested = false
            day = .now
            takePhoto()
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button(action: takePhoto) {
                Label("Snap Plate", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                showingLibrary = true
            } label: {
                Label("Choose from Library", systemImage: "photo.on.rectangle")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)

            Button {
                showingFoodPicker = true
            } label: {
                Label("Add Food", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ToolbarContentBuilder
    private var dayNavigation: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Previous Day", systemImage: "chevron.left") {
                day = day.addingDays(-1)
            }
            Button("Next Day", systemImage: "chevron.right") {
                day = day.addingDays(1)
            }
            .disabled(day.isToday)
        }
        ToolbarItem(placement: .topBarLeading) {
            if !day.isToday {
                Button("Today") { day = .now }
            }
        }
    }

    private func takePhoto() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            showingCamera = true
        } else {
            // Simulator, or a device without a camera.
            showingLibrary = true
        }
    }
}

struct PlatePhoto: Identifiable {
    let id = UUID()
    let image: UIImage
}

#Preview {
    HomeView()
        .environment(\.managedObjectContext, Persistence.preview.viewContext)
        .environmentObject(AppRouter.shared)
}
