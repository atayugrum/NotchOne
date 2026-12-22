import AppKit
import ApplicationServices
import SwiftUI

/// What macOS lets NotchOne control.
///
/// macOS 27.3 renamed Accessibility to System & App Protection Override and changed two things:
/// it no longer shows a prompt for a newly installed app (it logs `notEntitled` and does
/// nothing) nor puts the app in the list, and an app can be allowed for chosen apps only.
/// `AXIsProcessTrusted` says yes to that too, but the volume keys don't reach the app then.
enum AccessibilityAccess: Equatable, Sendable {
    case off
    /// Chosen apps only (macOS 27.3 and later): not enough for the keys.
    case someApps
    case wholeMac

    /// `wholeMac` is macOS's answer about all apps, nil before 27.3, where the one answer
    /// there is can only mean the whole Mac.
    static func resolve(wholeMac: Bool?, trusted: Bool) -> AccessibilityAccess {
        switch wholeMac {
        case true?: .wholeMac
        case false?: trusted ? .someApps : .off
        case nil: trusted ? .wholeMac : .off
        }
    }

    static var current: AccessibilityAccess {
        resolve(wholeMac: wholeMacAllowed(prompt: false), trusted: AXIsProcessTrusted())
    }

    static var isAllowed: Bool { current == .wholeMac }

    /// macOS 27.3 and later: you add NotchOne to the list yourself.
    static var addedByHand: Bool { allApps != nil }

    /// For an Allow button. Up to 27.2 macOS's own prompt lists NotchOne and links to the
    /// switch; from 27.3 there may be no prompt, so the list is opened as well.
    @MainActor
    static func request() {
        guard !isAllowed else { return }
        SystemPromptWatcher.expectPrompt(stepsInNotch: addedByHand)
        if wholeMacAllowed(prompt: true) == nil {
            _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        } else {
            PrivacyPane.open("Privacy_Accessibility")
        }
    }

    /// For the hints that name the place in Privacy & Security: straight to it.
    @MainActor
    static func openList() {
        if addedByHand { request() } else { PrivacyPane.open("Privacy_Accessibility") }
    }

    /// What to do in the list the button opens; nil where macOS's prompt explains it.
    static func steps(for access: AccessibilityAccess, addedByHand: Bool = addedByHand) -> LocalizedStringKey? {
        guard addedByHand else { return nil }
        return switch access {
        case .off: "In the list that opens, press +, pick NotchOne, then choose “Override System Protections”."
        case .someApps: "Chosen apps only isn't enough. Remove NotchOne with −, add it again with +, then choose “Override System Protections”."
        case .wholeMac: nil
        }
    }

    // MARK: - macOS 27.3's question

    private static let promptKey = "AXTrustedCheckOptionPrompt"

    private static func wholeMacAllowed(prompt: Bool) -> Bool? {
        guard let allApps else { return nil }
        return AXIsProcessTrustedWithOptions([allApps.key: allApps.value, promptKey: prompt] as CFDictionary)
    }

    /// Looked up by name: linked against, they'd keep NotchOne from starting before 27.3, and
    /// Xcode 27.2 doesn't know them.
    private static let allApps: (key: String, value: String)? = {
        func constant(_ name: String) -> String? {
            let anyLoadedLibrary = UnsafeMutableRawPointer(bitPattern: -2)   // RTLD_DEFAULT
            guard let address = dlsym(anyLoadedLibrary, name) else { return nil }
            return address.assumingMemoryBound(to: CFString?.self).pointee as String?
        }
        guard let key = constant("kAXTrustedCheckOptionTargetBundleIdentifier"),
              let value = constant("kAXTrustedCheckTargetAllApplications")
        else { return nil }
        return (key, value)
    }()
}
