import SwiftUI

public struct StatusViewerView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var statuses: [ReadingStatus] = []
    @State private var selectedStatusName: String = ""
    @State private var galleries: [Gallery] = []
    @State private var searchText = ""
    @State private var sortByTitle = false
    @State private var showManagerSheet = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let cols = max(1, isLandscape ? settings.colLandStatus : settings.colPortStatus)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
            let dataUsage = container.networkPolicy.effectiveDataUsage(settings: settings)

            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(statuses) { status in
                                Button {
                                    selectedStatusName = status.name
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(status.swiftUIColor)
                                            .frame(width: 9, height: 9)
                                        Text(status.name)
                                            .font(.subheadline.weight(selectedStatusName == status.name ? .semibold : .regular))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                }
                                .buttonStyle(.plain)
                                .glassEffect(selectedStatusName == status.name ? .regular.interactive() : .clear, in: .capsule)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }

                ScrollView {
                    if galleries.isEmpty {
                        ContentUnavailableView(
                            "No Galleries in \(selectedStatusName.isEmpty ? "Status" : selectedStatusName)",
                            systemImage: "tag.circle",
                            description: Text("Assign a status from any gallery's detail page.")
                        )
                        .frame(minHeight: 320)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(galleries) { gallery in
                                NavigationLink(value: AppRoute.gallery(gallery, initialPage: nil)) {
                                    GalleryCardView(
                                        title: gallery.data.preferredTitle(for: settings.titleType),
                                        coverURL: gallery.data.thumbnail?.effectiveThumbnailURL ?? gallery.data.cover?.effectiveThumbnailURL,
                                        language: gallery.language,
                                        pageCount: gallery.data.pageCount,
                                        status: container.statusColorMap[gallery.id],
                                        showTitle: settings.showTitles,
                                        dataUsage: dataUsage
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .navigationTitle("Statuses")
        .searchable(text: $searchText, prompt: "Search in status")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    Button {
                        sortByTitle.toggle()
                    } label: {
                        Image(systemName: sortByTitle ? "textformat.abc" : "clock")
                    }
                    Button {
                        showManagerSheet = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
        }
        .sheet(isPresented: $showManagerSheet, onDismiss: {
            Task {
                await loadStatuses()
                await loadGalleries()
                await container.refreshCachedMetadata()
            }
        }) {
            StatusManagerView()
        }
        .task {
            await loadStatuses()
            await loadGalleries()
        }
        .onChange(of: selectedStatusName) { _, _ in
            Task { await loadGalleries() }
        }
        .onChange(of: searchText) { _, _ in
            Task { await loadGalleries() }
        }
        .onChange(of: sortByTitle) { _, _ in
            Task { await loadGalleries() }
        }
    }

    private func loadStatuses() async {
        statuses = (try? await container.database.fetchStatuses()) ?? []
        if selectedStatusName.isEmpty || !statuses.contains(where: { $0.name == selectedStatusName }) {
            selectedStatusName = statuses.first?.name ?? ""
        }
    }

    private func loadGalleries() async {
        guard !selectedStatusName.isEmpty else {
            galleries = []
            return
        }
        galleries = (try? await container.database.fetchGalleries(
            forStatus: selectedStatusName,
            query: searchText,
            sortByTitle: sortByTitle,
            host: settings.siteHost
        )) ?? []
    }
}

public struct StatusManagerView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var statuses: [ReadingStatus] = []
    @State private var editingStatus: ReadingStatus?
    @State private var showEditor = false
    @State private var editorName = ""
    @State private var editorColor = Color.accentColor
    @State private var errorText: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                ForEach(statuses) { status in
                    Button {
                        editingStatus = status
                        editorName = status.name
                        editorColor = status.swiftUIColor
                        errorText = nil
                        showEditor = true
                    } label: {
                        HStack {
                            Circle()
                                .fill(status.swiftUIColor)
                                .frame(width: 16, height: 16)
                            Text(status.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "pencil")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Task {
                                try? await container.database.deleteStatus(name: status.name)
                                await reload()
                            }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle("Manage Statuses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingStatus = nil
                        editorName = ""
                        editorColor = Color.accentColor
                        errorText = nil
                        showEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                NavigationStack {
                    Form {
                        TextField("Status Name", text: $editorName)
                        ColorPicker("Color", selection: $editorColor, supportsOpacity: false)
                        if let errorText {
                            Text(errorText)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    .navigationTitle(editingStatus == nil ? "New Status" : "Edit Status")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showEditor = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { saveStatus() }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .task {
            await reload()
        }
    }

    private func reload() async {
        statuses = (try? await container.database.fetchStatuses()) ?? []
        await container.refreshCachedMetadata()
    }

    private func saveStatus() {
        let trimmed = editorName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            errorText = "Name must be at least 2 characters."
            return
        }
        if editingStatus?.name != trimmed,
           statuses.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            errorText = "A status with this name already exists."
            return
        }
        let updated = ReadingStatus(name: trimmed, color: ReadingStatus.argbInt(from: editorColor))
        let oldName = editingStatus?.name
        Task {
            try? await container.database.upsertStatus(updated, oldName: oldName)
            showEditor = false
            await reload()
        }
    }
}
