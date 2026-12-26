import SwiftUI

public struct DownloadsView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var searchText = ""
    @State private var isSelecting = false
    @State private var selectedLocalPaths: Set<URL> = []
    @State private var selectedActiveIds: Set<Int> = []
    @State private var showSortSheet = false
    @State private var randomLocal: LocalGallery?
    @State private var exportStatusText: String?
    @State private var exportedShareURL: URL?

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let cols = max(1, isLandscape ? settings.colLandDownload : settings.colPortDownload)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)

            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if !filteredActive.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Active Queue")
                                    .font(.headline)
                                    .padding(.horizontal, 14)

                                ForEach(filteredActive) { item in
                                    activeDownloadRow(item)
                                        .padding(.horizontal, 14)
                                }
                            }
                        }

                        if !filteredLocal.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                if !filteredActive.isEmpty {
                                    Text("Downloaded")
                                        .font(.headline)
                                        .padding(.horizontal, 14)
                                }
                                LazyVGrid(columns: columns, spacing: 14) {
                                    ForEach(filteredLocal, id: \.directoryURL) { local in
                                        localGalleryCell(local)
                                    }
                                }
                                .padding(.horizontal, 12)
                            }
                        } else if filteredActive.isEmpty {
                            ContentUnavailableView(
                                "No Downloads",
                                systemImage: "arrow.down.circle",
                                description: Text("Downloaded galleries appear here and in the Files app under On My iPhone › NHClient.")
                            )
                            .frame(minHeight: 340)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, isSelecting ? 96 : 24)
                }
                .refreshable {
                    container.downloadManager.refreshLocalLibrary()
                }

                if isSelecting {
                    multiSelectGlassBar
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let exportStatusText {
                    Text(exportStatusText)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, isSelecting ? 74 : 16)
                }
            }
        }
        .navigationTitle("Downloads")
        .searchable(text: $searchText, prompt: "Filter downloads")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isSelecting {
                    Button("Done") {
                        withAnimation(.snappy) {
                            isSelecting = false
                            selectedLocalPaths.removeAll()
                            selectedActiveIds.removeAll()
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        Button {
                            randomLocal = filteredLocal.randomElement()
                        } label: {
                            Image(systemName: "shuffle")
                        }
                        .disabled(filteredLocal.isEmpty)

                        Button {
                            showSortSheet = true
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                        }

                        Button {
                            withAnimation(.snappy) { isSelecting = true }
                        } label: {
                            Image(systemName: "checkmark.circle")
                        }
                        .disabled(filteredLocal.isEmpty && filteredActive.isEmpty)
                    }
                }
            }
        }
        .sheet(isPresented: $showSortSheet) {
            LocalSortSheet()
        }
        .sheet(item: Binding(
            get: { exportedShareURL.map { ExportedURLToken(url: $0) } },
            set: { exportedShareURL = $0?.url }
        )) { token in
            ActivityShareSheet(items: [token.url])
        }
        .navigationDestination(item: $randomLocal) { local in
            GalleryDetailView(localGallery: local)
        }
        .onAppear {
            container.downloadManager.refreshLocalLibrary()
        }
    }

    private var filteredActive: [ActiveDownloadItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return container.downloadManager.activeDownloads }
        return container.downloadManager.activeDownloads.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private var filteredLocal: [LocalGallery] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return container.downloadManager.localGalleries }
        return container.downloadManager.localGalleries.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private func activeDownloadRow(_ item: ActiveDownloadItem) -> some View {
        let selected = selectedActiveIds.contains(item.id)
        return HStack(spacing: 12) {
            if isSelecting {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                ProgressView(value: item.progress)
                HStack {
                    Text("\(item.completedPages) / \(item.totalPages) pages · \(item.state.rawValue.capitalized)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let err = item.errorMessage {
                        Text("· \(err)")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
            }
            Spacer()
            if !isSelecting {
                HStack(spacing: 8) {
                    if item.state == .downloading {
                        Button {
                            container.downloadManager.pauseDownload(galleryId: item.id)
                        } label: {
                            Image(systemName: "pause.fill")
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            container.downloadManager.startDownload(galleryId: item.id)
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .buttonStyle(.glass)
                    }
                    Button(role: .destructive) {
                        container.downloadManager.cancelDownload(galleryId: item.id)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.glass)
                }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            if isSelecting {
                if selected { selectedActiveIds.remove(item.id) }
                else { selectedActiveIds.insert(item.id) }
            }
        }
    }

    @ViewBuilder
    private func localGalleryCell(_ local: LocalGallery) -> some View {
        let selected = selectedLocalPaths.contains(local.directoryURL)
        let card = ZStack(alignment: .topLeading) {
            GalleryCardView(
                title: local.title,
                coverURL: local.coverURL,
                language: local.metadata?.tags.detectedLanguage ?? .unknown,
                pageCount: local.pageCount,
                status: container.statusColorMap[local.id],
                showTitle: settings.showTitles,
                dataUsage: .full
            )
            if isSelecting {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.accentColor : Color.white)
                    .padding(8)
                    .shadow(radius: 3)
            }
        }

        if isSelecting {
            card.onTapGesture {
                if selected { selectedLocalPaths.remove(local.directoryURL) }
                else { selectedLocalPaths.insert(local.directoryURL) }
            }
        } else {
            NavigationLink(value: AppRoute.localGallery(local)) {
                card
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button {
                    exportSelected(locals: [local], asPDF: true)
                } label: {
                    Label("Export PDF", systemImage: "doc.richtext")
                }
                Button {
                    exportSelected(locals: [local], asPDF: false)
                } label: {
                    Label("Export ZIP", systemImage: "archivebox")
                }
                Button(role: .destructive) {
                    container.downloadManager.deleteLocalGallery(local)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    private var multiSelectGlassBar: some View {
        let hasLocal = !selectedLocalPaths.isEmpty
        let hasActive = !selectedActiveIds.isEmpty
        return GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    selectedLocalPaths = Set(filteredLocal.map(\.directoryURL))
                    selectedActiveIds = Set(filteredActive.map(\.id))
                } label: {
                    Image(systemName: "checklist")
                        .frame(width: 40, height: 40)
                }
                .glassEffect(.regular.interactive(), in: .circle)

                if hasActive && !hasLocal {
                    Button {
                        for id in selectedActiveIds { container.downloadManager.pauseDownload(galleryId: id) }
                    } label: {
                        Image(systemName: "pause.fill").frame(width: 40, height: 40)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)

                    Button {
                        for id in selectedActiveIds { container.downloadManager.startDownload(galleryId: id) }
                    } label: {
                        Image(systemName: "play.fill").frame(width: 40, height: 40)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                }

                if hasLocal && !hasActive {
                    Button {
                        let chosen = filteredLocal.filter { selectedLocalPaths.contains($0.directoryURL) }
                        exportSelected(locals: chosen, asPDF: true)
                    } label: {
                        Text("PDF")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)

                    Button {
                        let chosen = filteredLocal.filter { selectedLocalPaths.contains($0.directoryURL) }
                        exportSelected(locals: chosen, asPDF: false)
                    } label: {
                        Text("ZIP")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }

                Button(role: .destructive) {
                    for id in selectedActiveIds { container.downloadManager.cancelDownload(galleryId: id) }
                    for local in filteredLocal where selectedLocalPaths.contains(local.directoryURL) {
                        container.downloadManager.deleteLocalGallery(local)
                    }
                    selectedLocalPaths.removeAll()
                    selectedActiveIds.removeAll()
                    isSelecting = false
                } label: {
                    Image(systemName: "trash.fill")
                        .foregroundStyle(.red)
                        .frame(width: 40, height: 40)
                }
                .disabled(!hasLocal && !hasActive)
                .glassEffect(.regular.interactive(), in: .circle)
            }
            .padding(.horizontal, 12)
        }
    }

    private func exportSelected(locals: [LocalGallery], asPDF: Bool) {
        guard !locals.isEmpty else { return }
        Task {
            var lastURL: URL?
            for (idx, local) in locals.enumerated() {
                exportStatusText = "Exporting \(asPDF ? "PDF" : "ZIP") (\(idx + 1)/\(locals.count))…"
                do {
                    if asPDF {
                        lastURL = try await container.exportConverter.createPDF(from: local)
                    } else {
                        lastURL = try await container.exportConverter.createZIP(from: local)
                    }
                } catch {
                    exportStatusText = error.localizedDescription
                }
            }
            exportStatusText = "Saved to Files › NHClient › \(asPDF ? "PDF" : "ZIP")"
            if locals.count == 1, let lastURL {
                exportedShareURL = lastURL
            }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            exportStatusText = nil
        }
    }
}

private struct ExportedURLToken: Identifiable {
    let id = UUID()
    let url: URL
}

private struct LocalSortSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Picker("Sort By", selection: Binding(
                    get: { settings.localSortType.field },
                    set: {
                        settings.localSortType.field = $0
                        container.downloadManager.resortLocalLibrary()
                    }
                )) {
                    ForEach(LocalSortType.Field.allCases) { field in
                        Text(field.displayName).tag(field)
                    }
                }
                .pickerStyle(.inline)

                Toggle("Descending", isOn: Binding(
                    get: { settings.localSortType.descending },
                    set: {
                        settings.localSortType.descending = $0
                        container.downloadManager.resortLocalLibrary()
                    }
                ))
            }
            .navigationTitle("Sort Downloads")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
