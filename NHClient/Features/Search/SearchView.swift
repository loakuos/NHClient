import SwiftUI

public struct SearchView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @Binding public var searchText: String

    @State private var showAdvanced = false
    @State private var selectedTags: [Tag] = []
    @State private var ranges = Ranges()
    @State private var customTagCounter = 100_000_000
    @State private var tagPickerType: TagType?
    @State private var submittedFeed: FeedQuery?
    @State private var directGalleryId: Int?

    public init(searchText: Binding<String>) {
        self._searchText = searchText
    }

    public var body: some View {
        List {
            if let numericId = Int(searchText.trimmingCharacters(in: .whitespaces)), numericId > 0 {
                Section {
                    Button {
                        settings.addSearchHistory(String(numericId))
                        directGalleryId = numericId
                    } label: {
                        Label("Open Gallery #\(numericId)", systemImage: "number.circle.fill")
                            .font(.headline)
                    }
                }
            }

            if showAdvanced {
                advancedFiltersSection
            }

            if !settings.searchHistory.isEmpty {
                Section {
                    ForEach(settings.searchHistory, id: \.self) { term in
                        Button {
                            searchText = term
                            executeSearch(query: term)
                        } label: {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.secondary)
                                Text(term)
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                settings.removeSearchHistory(term)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Recent Searches")
                        Spacer()
                        Button("Clear") {
                            settings.searchHistory = []
                        }
                        .font(.caption)
                    }
                }
            } else if !showAdvanced {
                ContentUnavailableView(
                    "Search Galleries",
                    systemImage: "magnifyingglass",
                    description: Text("Enter keywords, a 6-digit gallery ID, or enable Advanced Filters for tags and ranges.")
                )
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Search")
        .searchable(text: $searchText, prompt: "Title, tag, or gallery ID")
        .onSubmit(of: .search) {
            executeSearch(query: searchText)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy) {
                        showAdvanced.toggle()
                    }
                    if showAdvanced && selectedTags.isEmpty {
                        Task { await loadDefaultAdvancedTags() }
                    }
                } label: {
                    Label(showAdvanced ? "Hide Filters" : "Advanced", systemImage: showAdvanced ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
            }
        }
        .sheet(item: $tagPickerType) { type in
            TagAutocompleteSheet(type: type) { tag in
                addTag(tag)
            }
        }
        .navigationDestination(item: $submittedFeed) { feed in
            FeedView(initialQuery: feed)
        }
        .navigationDestination(item: $directGalleryId) { id in
            GalleryDetailView(galleryId: id)
        }
    }

    @ViewBuilder
    private var advancedFiltersSection: some View {
        Section("Page Range") {
            HStack {
                TextField("Min", value: $ranges.fromPage, format: .number)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Text("to")
                    .foregroundStyle(.secondary)
                TextField("Max", value: $ranges.toPage, format: .number)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                if ranges.fromPage != nil || ranges.toPage != nil {
                    Button("Reset") {
                        ranges.fromPage = nil
                        ranges.toPage = nil
                    }
                    .font(.caption)
                }
            }
        }

        Section("Upload Time Range") {
            HStack {
                Text("From")
                    .frame(width: 44, alignment: .leading)
                TextField("Value", value: $ranges.fromDate, format: .number)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Picker("Unit", selection: Binding(
                    get: { ranges.fromDateUnit ?? .day },
                    set: { ranges.fromDateUnit = $0 }
                )) {
                    ForEach(Ranges.TimeUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
                .labelsHidden()
            }
            HStack {
                Text("To")
                    .frame(width: 44, alignment: .leading)
                TextField("Value", value: $ranges.toDate, format: .number)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Picker("Unit", selection: Binding(
                    get: { ranges.toDateUnit ?? .day },
                    set: { ranges.toDateUnit = $0 }
                )) {
                    ForEach(Ranges.TimeUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
                .labelsHidden()
            }
            if ranges.fromDate != nil || ranges.toDate != nil {
                Button("Reset Upload Range") {
                    ranges.fromDate = nil
                    ranges.fromDateUnit = nil
                    ranges.toDate = nil
                    ranges.toDateUnit = nil
                }
                .font(.caption)
            }
        }

        let categories: [TagType] = [.parody, .character, .tag, .artist, .group, .language, .category]
        ForEach(categories) { type in
            Section {
                let matching = selectedTags.filter { $0.type == type }
                FlowLayout(spacing: 6) {
                    ForEach(matching) { tag in
                        Button {
                            cycleTagStatus(tag)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: chipIcon(for: tag.status))
                                    .font(.caption2.bold())
                                Text(tag.name)
                                    .font(.caption.weight(.medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(chipBackground(for: tag.status), in: Capsule())
                            .foregroundStyle(chipForeground(for: tag.status))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if type != .language && type != .category {
                                Button(role: .destructive) {
                                    selectedTags.removeAll { $0.id == tag.id && $0.name == tag.name }
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }

                    if type != .language && type != .category {
                        Button {
                            tagPickerType = type
                        } label: {
                            Label("Add", systemImage: "plus")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                        }
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text(type.displayName)
            }
        }

        Section {
            Button {
                executeSearch(query: searchText)
            } label: {
                Label("Run Advanced Search", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .listRowBackground(Color.clear)
        }
    }

    private func executeSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !showAdvanced, let numericId = Int(trimmed), numericId > 0 {
            settings.addSearchHistory(trimmed)
            directGalleryId = numericId
            return
        }
        guard !trimmed.isEmpty || showAdvanced else { return }
        if !trimmed.isEmpty {
            settings.addSearchHistory(trimmed)
        }
        if showAdvanced {
            let activeTags = selectedTags.filter { $0.status != .default }
            if ranges.fromDate != nil && ranges.fromDateUnit == nil { ranges.fromDateUnit = .day }
            if ranges.toDate != nil && ranges.toDateUnit == nil { ranges.toDateUnit = .day }
            submittedFeed = FeedQuery(
                mode: .search(
                    query: trimmed,
                    tags: activeTags,
                    ranges: ranges.isDefault ? nil : ranges,
                    isAdvanced: true
                ),
                page: 1,
                sort: settings.sortType,
                language: settings.onlyLanguage
            )
        } else {
            submittedFeed = FeedQuery(
                mode: .search(query: trimmed, tags: [], ranges: nil, isAdvanced: false),
                page: 1,
                sort: settings.sortType,
                language: settings.onlyLanguage
            )
        }
    }

    private func loadDefaultAdvancedTags() async {
        var collected: [Tag] = []
        var seenNames = Set<String>()

        func appendUnique(_ tag: Tag) {
            let key = "\(tag.type.rawValue):\(tag.name.lowercased())"
            if seenNames.insert(key).inserted {
                collected.append(tag)
            }
        }

        for type in [TagType.tag, .parody, .character, .artist, .group] {
            let top = (try? await container.database.fetchTopTags(type: type, limit: settings.topTagLimit)) ?? []
            top.forEach(appendUnique)
        }
        let filtered = (try? await container.database.fetchAllFilteredTags()) ?? []
        filtered.forEach(appendUnique)

        let categories = (try? await container.database.fetchTags(type: .category, limit: 50)) ?? []
        categories.forEach(appendUnique)

        let languages = (try? await container.database.fetchTags(type: .language, limit: 20)) ?? []
        for var lang in languages {
            if lang.id == settings.onlyLanguage.tagId {
                lang.status = .accepted
            }
            appendUnique(lang)
        }

        selectedTags = collected
    }

    private func addTag(_ tag: Tag) {
        if !selectedTags.contains(where: { $0.type == tag.type && $0.name.caseInsensitiveCompare(tag.name) == .orderedSame }) {
            var mutable = tag
            if mutable.id == SpecialTagIds.invalidId {
                mutable.id = customTagCounter
                customTagCounter += 1
            }
            mutable.status = .accepted
            selectedTags.append(mutable)
        }
    }

    private func cycleTagStatus(_ tag: Tag) {
        guard let idx = selectedTags.firstIndex(where: { $0.id == tag.id && $0.name == tag.name }) else { return }
        let allowAvoided = tag.type != .language && tag.type != .category
        selectedTags[idx].status = selectedTags[idx].status.next(allowAvoided: allowAvoided)
    }

    private func chipIcon(for status: TagStatus) -> String {
        switch status {
        case .default: return "circle"
        case .accepted: return "checkmark.circle.fill"
        case .avoided: return "xmark.circle.fill"
        }
    }

    private func chipBackground(for status: TagStatus) -> Color {
        switch status {
        case .default: return Color(.secondarySystemFill)
        case .accepted: return Color.green.opacity(0.22)
        case .avoided: return Color.red.opacity(0.22)
        }
    }

    private func chipForeground(for status: TagStatus) -> Color {
        switch status {
        case .default: return .primary
        case .accepted: return .green
        case .avoided: return .red
        }
    }
}

private struct TagAutocompleteSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    let type: TagType
    let onSelect: (Tag) -> Void

    @State private var query = ""
    @State private var results: [Tag] = []

    var body: some View {
        NavigationStack {
            List {
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !results.contains(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                    Button {
                        onSelect(Tag(id: SpecialTagIds.invalidId, name: trimmed.lowercased(), type: type, status: .accepted))
                        dismiss()
                    } label: {
                        Label("Add custom \"\(trimmed.lowercased())\"", systemImage: "plus.circle.fill")
                    }
                }

                ForEach(results) { tag in
                    Button {
                        onSelect(tag)
                        dismiss()
                    } label: {
                        HStack {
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
            }
            .navigationTitle("Add \(type.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search \(type.displayName.lowercased())")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task(id: query) {
                results = (try? await container.database.fetchTags(type: type, query: query, limit: 100)) ?? []
            }
        }
    }
}
