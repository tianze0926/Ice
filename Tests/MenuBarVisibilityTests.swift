//
//  MenuBarVisibilityTests.swift
//  Ice
//

// Standalone regression checks, using the production visibility manager:
// swiftc Ice/MenuBar/MenuBarVisibilityManager.swift Tests/MenuBarVisibilityTests.swift -o /tmp/ice-visibility-tests
// /tmp/ice-visibility-tests

import CoreGraphics

/// Replaces WindowServer calls so these checks do not change the desktop.
@MainActor
enum Bridging {
    static var overrides = [CGDirectDisplayID: Bool]()
    static var calls = [(displayID: CGDirectDisplayID, visible: Bool)]()
    static var isAvailable = true
    static var failsToShow = false
    static var failsToRestore = false

    static func reset() {
        overrides.removeAll()
        calls.removeAll()
        isAvailable = true
        failsToShow = false
        failsToRestore = false
    }

    static func getMenuBarVisibilityOverride(for displayID: CGDirectDisplayID) -> Bool? {
        isAvailable ? overrides[displayID, default: false] : nil
    }

    @discardableResult
    static func setMenuBarVisibilityOverride(_ visible: Bool, for displayID: CGDirectDisplayID) -> Bool {
        calls.append((displayID, visible))
        guard !(visible ? failsToShow : failsToRestore) else {
            return false
        }
        overrides[displayID] = visible
        return true
    }
}

@main
@MainActor
struct MenuBarVisibilityTests {
    static func main() {
        check("closing the panel restores auto-hide") { manager in
            precondition(manager.retainVisibility(for: 1))
            precondition(Bridging.overrides[1] == true)
            manager.releaseVisibility(for: 1)
            precondition(Bridging.overrides[1] == false)
        }

        check("closing the panel does not hide the menu bar during an item click") { manager in
            precondition(manager.retainVisibility(for: 1)) // Panel.
            precondition(manager.retainVisibility(for: 1)) // Left or right click.
            manager.releaseVisibility(for: 1) // Panel closes before clicking.
            precondition(Bridging.overrides[1] == true)
            precondition(Bridging.calls.count == 1)
            manager.releaseVisibility(for: 1) // Click finishes or throws.
            precondition(Bridging.overrides[1] == false)
        }

        check("an existing visibility override is preserved") { manager in
            Bridging.overrides[1] = true
            precondition(manager.retainVisibility(for: 1))
            manager.releaseVisibility(for: 1)
            precondition(Bridging.overrides[1] == true)
            precondition(Bridging.calls.isEmpty)
        }

        check("display visibility is independent") { manager in
            precondition(manager.retainVisibility(for: 1))
            precondition(manager.retainVisibility(for: 2))
            manager.releaseVisibility(for: 1)
            precondition(Bridging.overrides[1] == false)
            precondition(Bridging.overrides[2] == true)
            manager.releaseVisibility(for: 2)
            precondition(Bridging.overrides[2] == false)
        }

        check("quitting restores all owned overrides, including overlapping interactions") { manager in
            Bridging.overrides[3] = true
            precondition(manager.retainVisibility(for: 1))
            precondition(manager.retainVisibility(for: 1))
            precondition(manager.retainVisibility(for: 2))
            precondition(manager.retainVisibility(for: 3))
            manager.restoreAll()
            precondition(Bridging.overrides[1] == false)
            precondition(Bridging.overrides[2] == false)
            precondition(Bridging.overrides[3] == true)
            let callCount = Bridging.calls.count
            manager.releaseVisibility(for: 1)
            manager.restoreAll()
            precondition(Bridging.calls.count == callCount)
        }

        check("missing APIs leave the desktop untouched") { manager in
            Bridging.isAvailable = false
            precondition(!manager.retainVisibility(for: 1))
            manager.releaseVisibility(for: 1)
            manager.restoreAll()
            precondition(Bridging.calls.isEmpty)
        }

        check("a failed reveal does not acquire visibility") { manager in
            Bridging.failsToShow = true
            precondition(!manager.retainVisibility(for: 1))
            manager.releaseVisibility(for: 1)
            manager.restoreAll()
            precondition(Bridging.calls.count == 1)
            precondition(Bridging.overrides[1] == nil)
        }

        check("failed restoration is retried at shutdown") { manager in
            precondition(manager.retainVisibility(for: 1))
            Bridging.failsToRestore = true
            manager.releaseVisibility(for: 1)
            precondition(Bridging.overrides[1] == true)
            manager.restoreAll()
            precondition(Bridging.overrides[1] == true)
            Bridging.failsToRestore = false
            manager.restoreAll()
            precondition(Bridging.overrides[1] == false)
        }
    }

    private static func check(_ name: String, body: (MenuBarVisibilityManager) -> Void) {
        Bridging.reset()
        body(MenuBarVisibilityManager())
        print("PASS: \(name)")
    }
}
