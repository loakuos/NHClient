import SwiftUI

public struct FloatingPageSwitcher: View {
    public let currentPage: Int
    public let totalPages: Int
    public let onSelectPage: (Int) -> Void

    @State private var showingJumpSheet = false
    @State private var jumpPageInput = ""

    public init(currentPage: Int, totalPages: Int, onSelectPage: @escaping (Int) -> Void) {
        self.currentPage = currentPage
        self.totalPages = max(1, totalPages)
        self.onSelectPage = onSelectPage
    }

    public var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    onSelectPage(1)
                } label: {
                    Image(systemName: "chevron.backward.2")
                        .font(.callout.weight(.semibold))
                        .frame(width: 34, height: 34)
                }
                .disabled(currentPage <= 1)
                .glassEffect(.regular.interactive(), in: .circle)

                Button {
                    onSelectPage(max(1, currentPage - 1))
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.callout.weight(.semibold))
                        .frame(width: 34, height: 34)
                }
                .disabled(currentPage <= 1)
                .glassEffect(.regular.interactive(), in: .circle)

                Button {
                    jumpPageInput = String(currentPage)
                    showingJumpSheet = true
                } label: {
                    Text("\(currentPage) / \(totalPages)")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                }
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    onSelectPage(min(totalPages, currentPage + 1))
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.callout.weight(.semibold))
                        .frame(width: 34, height: 34)
                }
                .disabled(currentPage >= totalPages)
                .glassEffect(.regular.interactive(), in: .circle)

                Button {
                    onSelectPage(totalPages)
                } label: {
                    Image(systemName: "chevron.forward.2")
                        .font(.callout.weight(.semibold))
                        .frame(width: 34, height: 34)
                }
                .disabled(currentPage >= totalPages)
                .glassEffect(.regular.interactive(), in: .circle)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .alert("Go to Page", isPresented: $showingJumpSheet) {
            TextField("1 – \(totalPages)", text: $jumpPageInput)
                .keyboardType(.numberPad)
            Button("Go") {
                if let target = Int(jumpPageInput.trimmingCharacters(in: .whitespaces)) {
                    onSelectPage(max(1, min(totalPages, target)))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a page number between 1 and \(totalPages).")
        }
    }
}

public struct CensorOverlayView: View {
    public let onReveal: () -> Void

    public init(onReveal: @escaping () -> Void) {
        self.onReveal = onReveal
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
            VStack(spacing: 8) {
                Image(systemName: "eye.slash.fill")
                    .font(.title3)
                Text("Filtered Tag")
                    .font(.caption.weight(.semibold))
                Text("Tap to Reveal")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 14))
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onReveal)
    }
}

public struct PrivacyBlurOverlay: View {
    public init() {}

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("NHClient")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

public struct AppLockView: View {
    @Bindable var lockManager: AppLockManager

    public init(lockManager: AppLockManager) {
        self.lockManager = lockManager
    }

    public var body: some View {
        ZStack {
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(.tint)
                    .padding(24)
                    .glassEffect(.regular, in: .circle)

                VStack(spacing: 6) {
                    Text("NHClient Locked")
                        .font(.title2.bold())
                    if let error = lockManager.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }

                Button {
                    Task { await lockManager.unlock() }
                } label: {
                    Label("Unlock", systemImage: "faceid")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.glassProminent)
            }
            .padding()
        }
        .task {
            await lockManager.unlock()
        }
    }
}
