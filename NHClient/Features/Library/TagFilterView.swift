import SwiftUI

public struct TagFilterView: View {
    public enum FilterTab: Int, CaseIterable, Identifiable {
        case applied = 0
        case tags = 1
        case artists = 2
        case characters = 3
        case parodies = 4
        case groups = 5

        public var id: Int { rawValue }

        public var title: String {
            switch self {
            case .applied: return "Applied"
            case .tags: return "Tags"
            case .artists: return "Artists"
            case .characters: return "Characters"
            case .parodies: return "Parodies"
            case .groups: return "Groups"
            }
        }

        public var tagType: TagType? {
            switch self {
            case .applied: return nil
            case .tags: return .tag
            case .artists: return .artist
            case .characters: return .character
            case .parodies: return .parody
            case .groups: return .group
            }
        }
    }

    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var selectedTab: FilterTab
    @State private var searchText = ""
    @State private var tags: [Tag] = []
    @State private var showResetConfirm = false
    @State private var showMinCountAlert = false
    @State private var minCountInput = ""
    @State private var isSyncing = false

    public init(initialTab: TagType? = nil) {
        let initial: FilterTab
        switch initialTab {
        case .tag: initial = .tags
        case .artist: initial = .artists
        case .character: initial = .characters
        case .parody: initial = .parodies
        case .group: initial = .groups
        default: initial = .applied
        }
        self._selectedTab = State(initialValue: initial)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(FilterTab.allCases) { tab in
                            Button {
                                selectedTab = tab
                            } label: {
                                Text(tab.title)
                                    .font(.subheadline.weight(selectedTab == tab ? .semibold : .regular))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.primary)
                            .glassEffect(selectedTab == tab ? .regular.interactive() : .clear, in: .capsule)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }

            if tags.isEmpty {
                ContentUnavailableView(
                    selectedTab == .applied ? "No Active Tag Filters" : "No Tags Found",
                    systemImage: "number.square",
                    description: Text(selectedTab == .applied
                        ? "Tap any tag in other tabs to Include (green) or Exclude (red) it from feeds."
                        : "Sync tags or lower the minimum count filter.")
                )
            } else {
                List(tags) { tag in
                    Button {
                        cycleStatus(for: tag)
                    } label: {
                        HStack {
                            Image(systemName: statusIcon(tag.status))
                                .foregroundStyle(statusColor(tag.status))
                            Text(tag.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if tag.count > 0 {
                                Text("\(tag.count)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Tag Filters")
        .searchable(text: $searchText, prompt: "Search \(selectedTab.title.lowercased())")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        settings.tagSortByName.toggle()
                        Task { await loadTags() }
                    } label: {
                        Label(
                            settings.tagSortByName ? "Sort by Popularity" : "Sort by Name",
                            systemImage: settings.tagSortByName ? "flame" : "textformat.abc"
                        )
                    }

                    Button {
                        minCountInput = String(settings.tagMinCount)
                        showMinCountAlert = true
                    } label: {
                        Label("Min Tag Count (\(settings.tagMinCount))", systemImage: "slider.horizontal.3")
                    }

                    Button {
                        Task {
                            isSyncing = true
                            if let res = await container.tagScrapeService.syncIfNeeded(
                                lastSyncDate: nil,
                                lastVersion: settings.lastTagVersion,
                                force: true
                            ), res.synced {
                                settings.lastTagSyncDate = Date()
                                settings.lastTagVersion = res.newVersion
                            }
                            isSyncing = false
                            await loadTags()
                        }
                    } label: {
                        Label(isSyncing ? "Syncing Tags…" : "Sync Tag Database", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(isSyncing)

                    Divider()

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label("Reset This List", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("Clear filters in \(selectedTab.title)?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset Filters", role: .destructive) {
                Task {
                    try? await container.database.resetTagStatuses(for: selectedTab.tagType)
                    await container.refreshCachedMetadata()
                    await loadTags()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Minimum Tag Count", isPresented: $showMinCountAlert) {
            TextField("2 – 100", text: $minCountInput)
                .keyboardType(.numberPad)
            Button("Apply") {
                if let val = Int(minCountInput.trimmingCharacters(in: .whitespaces)) {
                    settings.tagMinCount = max(0, min(1000, val))
                    Task { await loadTags() }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .task(id: "\(selectedTab.rawValue)_\(searchText)_\(settings.tagSortByName)_\(settings.tagMinCount)") {
            await loadTags()
        }
    }

    private func loadTags() async {
        tags = (try? await container.database.fetchTags(
            type: selectedTab.tagType,
            query: searchText,
            minCount: selectedTab == .applied ? 0 : settings.tagMinCount,
            sortByName: settings.tagSortByName,
            onlyFiltered: selectedTab == .applied,
            limit: 500
        )) ?? []
    }

    private func cycleStatus(for tag: Tag) {
        let next = tag.status.next()
        if let idx = tags.firstIndex(where: { $0.id == tag.id }) {
            tags[idx].status = next
            if selectedTab == .applied && next == .default {
                tags.remove(at: idx)
            }
        }
        Task {
            try? await container.database.updateTagStatus(tagId: tag.id, status: next)
            await container.refreshCachedMetadata()
        }
    }

    private func statusIcon(_ status: TagStatus) -> String {
        switch status {
        case .default: return "circle"
        case .accepted: return "checkmark.circle.fill"
        case .avoided: return "xmark.circle.fill"
        }
    }

    private func statusColor(_ status: TagStatus) -> Color {
        switch status {
        case .default: return .secondary
        case .accepted: return .green
        case .avoided: return .red
        }
    }
}
