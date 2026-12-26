import Foundation
import LocalAuthentication
import Observation
import UIKit

@MainActor
@Observable
public final class AppLockManager {
    public private(set) var isLocked: Bool = false
    public private(set) var lastError: String?

    public init(requireAuth: Bool) {
        self.isLocked = requireAuth
    }

    public func lockIfRequired(settings: AppSettings) {
        if settings.requireDeviceAuth {
            isLocked = true
        }
    }

    public func unlock() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            lastError = error?.localizedDescription ?? "Device authentication is not configured."
            isLocked = false
            return
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Authenticate to unlock NHClient."
            )
            if success {
                lastError = nil
                isLocked = false
            }
        } catch {
            lastError = error.localizedDescription
        }
    }
}

public enum DisguiseIconOption: String, CaseIterable, Identifiable, Sendable {
    case defaultIcon = "default"
    case calculator = "AppIconCalculator"
    case notes = "AppIconNotes"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .defaultIcon: return "Default (NHClient)"
        case .calculator: return "Calculator"
        case .notes: return "Notes"
        }
    }

    public var iconName: String? {
        self == .defaultIcon ? nil : rawValue
    }

    public var systemSymbol: String {
        switch self {
        case .defaultIcon: return "books.vertical.fill"
        case .calculator: return "plus.forwardslash.minus"
        case .notes: return "note.text"
        }
    }
}

@MainActor
public enum AppIconManager {
    public static var currentOption: DisguiseIconOption {
        guard let name = UIApplication.shared.alternateIconName else { return .defaultIcon }
        return DisguiseIconOption(rawValue: name) ?? .defaultIcon
    }

    public static func apply(_ option: DisguiseIconOption) async throws {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        try await UIApplication.shared.setAlternateIconName(option.iconName)
    }
}
