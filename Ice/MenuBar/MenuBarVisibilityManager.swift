//
//  MenuBarVisibilityManager.swift
//  Ice
//

import CoreGraphics

/// Keeps the system menu bar revealed while an Ice Bar interaction is in progress.
@MainActor
final class MenuBarVisibilityManager {
    private struct Context {
        var retainCount = 1
        let wasOverridden: Bool
    }

    private var contexts = [CGDirectDisplayID: Context]()

    /// Retains visibility on a display without changing the user's auto-hide setting.
    @discardableResult
    func retainVisibility(for displayID: CGDirectDisplayID) -> Bool {
        if var context = contexts[displayID] {
            context.retainCount += 1
            contexts[displayID] = context
            return true
        }

        guard let wasOverridden = Bridging.getMenuBarVisibilityOverride(for: displayID) else {
            return false
        }
        guard wasOverridden || Bridging.setMenuBarVisibilityOverride(true, for: displayID) else {
            return false
        }

        contexts[displayID] = Context(wasOverridden: wasOverridden)
        return true
    }

    /// Releases one interaction, restoring the previous state after the last one.
    func releaseVisibility(for displayID: CGDirectDisplayID) {
        guard var context = contexts[displayID] else {
            return
        }
        context.retainCount -= 1
        if context.retainCount > 0 {
            contexts[displayID] = context
            return
        }
        if !context.wasOverridden && !Bridging.setMenuBarVisibilityOverride(false, for: displayID) {
            // Keep failed restorations so shutdown can retry them.
            contexts[displayID] = context
            return
        }
        contexts.removeValue(forKey: displayID)
    }

    /// Restores all displays when the app quits.
    func restoreAll() {
        let currentContexts = contexts
        contexts.removeAll()
        for (displayID, context) in currentContexts where !context.wasOverridden {
            if !Bridging.setMenuBarVisibilityOverride(false, for: displayID) {
                contexts[displayID] = context
            }
        }
    }
}
