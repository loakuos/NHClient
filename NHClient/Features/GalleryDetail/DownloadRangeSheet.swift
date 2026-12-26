import SwiftUI

public struct DownloadRangeSheet: View {
    public let gallery: Gallery
    public let onConfirm: (Int, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var startPage: Int = 1
    @State private var endPage: Int

    public init(gallery: Gallery, onConfirm: @escaping (Int, Int) -> Void) {
        self.gallery = gallery
        self.onConfirm = onConfirm
        self._endPage = State(initialValue: max(1, gallery.data.pageCount))
    }

    public var body: some View {
        let total = max(1, gallery.data.pageCount)
        NavigationStack {
            Form {
                Section("Page Range") {
                    Stepper("From Page: \(startPage)", value: $startPage, in: 1...total)
                        .onChange(of: startPage) { _, newVal in
                            if newVal > endPage { endPage = newVal }
                        }
                    Stepper("To Page: \(endPage)", value: $endPage, in: startPage...total)
                }

                Section {
                    Button {
                        startPage = 1
                        endPage = total
                    } label: {
                        Label("Select All \(total) Pages", systemImage: "checkmark.circle")
                    }
                }
            }
            .navigationTitle("Download Pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Download") {
                        onConfirm(startPage - 1, endPage - 1)
                        dismiss()
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
