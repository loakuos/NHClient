import SwiftUI

public struct StatusPickerSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    public let gallery: Gallery
    public let currentStatus: ReadingStatus?
    public let onUpdated: (ReadingStatus?) -> Void

    @State private var statuses: [ReadingStatus] = []
    @State private var showCreateSheet = false
    @State private var newStatusName = ""
    @State private var newStatusColor = Color.accentColor
    @State private var createError: String?

    public init(gallery: Gallery, currentStatus: ReadingStatus?, onUpdated: @escaping (ReadingStatus?) -> Void) {
        self.gallery = gallery
        self.currentStatus = currentStatus
        self.onUpdated = onUpdated
    }

    public var body: some View {
        NavigationStack {
            List {
                Section("Reading Status") {
                    ForEach(statuses) { status in
                        Button {
                            Task {
                                try? await container.database.assignStatus(gallery: gallery, statusName: status.name)
                                onUpdated(status)
                                dismiss()
                            }
                        } label: {
                            HStack {
                                Circle()
                                    .fill(status.swiftUIColor)
                                    .frame(width: 14, height: 14)
                                Text(status.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if currentStatus?.name == status.name {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }

                if currentStatus != nil {
                    Section {
                        Button(role: .destructive) {
                            Task {
                                try? await container.database.removeStatusAssignment(galleryId: gallery.id)
                                onUpdated(nil)
                                dismiss()
                            }
                        } label: {
                            Label("Remove Status", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle("Set Status")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newStatusName = ""
                        createError = nil
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                NavigationStack {
                    Form {
                        TextField("Status Name", text: $newStatusName)
                        ColorPicker("Color", selection: $newStatusColor, supportsOpacity: false)
                        if let createError {
                            Text(createError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    .navigationTitle("New Status")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showCreateSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                createStatus()
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            statuses = (try? await container.database.fetchStatuses()) ?? []
        }
    }

    private func createStatus() {
        let trimmed = newStatusName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            createError = "Name must be at least 2 characters."
            return
        }
        guard !statuses.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            createError = "A status with this name already exists."
            return
        }
        let status = ReadingStatus(name: trimmed, color: ReadingStatus.argbInt(from: newStatusColor))
        Task {
            try? await container.database.upsertStatus(status)
            try? await container.database.assignStatus(gallery: gallery, statusName: status.name)
            onUpdated(status)
            showCreateSheet = false
            dismiss()
        }
    }
}
