import AppKit
import ApplicationServices
import Foundation
import SystemConfiguration

enum ArrangeAutomationError: LocalizedError {
    case accessibilityNotGranted
    case systemSettingsNotFound
    case arrangeButtonNotFound
    case arrangementViewNotFound
    case notEnoughDisplays(found: Int)
    case localDisplayNotMatched(localName: String, found: [String])
    case dragFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityNotGranted:
            return "Accessibility permission is required to move the tile in System Settings → Displays."
        case .systemSettingsNotFound:
            return "Could not open System Settings."
        case .arrangeButtonNotFound:
            return "Couldn't find the Arrange… button in Displays. Make sure Universal Control is currently connected."
        case .arrangementViewNotFound:
            return "Opened Displays, but couldn't find the Arrangement View sheet."
        case .notEnoughDisplays(let found):
            return "Expected at least 2 displays in Arrangement View, found \(found). Make sure Universal Control is active."
        case .localDisplayNotMatched(let localName, let found):
            return "Couldn't match this Mac (\(localName)) among Arrangement View tiles: \(found.joined(separator: ", "))."
        case .dragFailed:
            return "Could not synthesize mouse drag events."
        }
    }
}

struct DisplayTile {
    let element: AXUIElement
    let name: String
    let rect: CGRect
}

final class DisplaysArrangeAutomator: @unchecked Sendable {
    private let systemSettingsBundleID = "com.apple.systempreferences"

    static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func apply(target: AlignmentTarget) throws -> AlignmentOutcome {
        guard Self.isAccessibilityTrusted(prompt: false) else {
            throw ArrangeAutomationError.accessibilityNotGranted
        }

        let savedMouseLocation = CGEvent(source: nil)?.location
        let wasSettingsRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == systemSettingsBundleID
        }

        let app = try openDisplaysSettings()
        let appEl = AXUIElementCreateApplication(app.processIdentifier)

        // Ensure the Arrange sheet is open and its entrance animation has settled.
        let sheet = try openArrangeSheet(appEl: appEl)
        Thread.sleep(forTimeInterval: 0.35)
        defer {
            // Always try to close the Arrange sheet cleanly and wait for dismissal animation.
            if let done = findButton(in: sheet, matching: { $0 == "Done" }) {
                AXUIElementPerformAction(done, kAXPressAction as CFString)
                let closeDeadline = Date().addingTimeInterval(1.0)
                while Date() < closeDeadline {
                    if let windows = attr(appEl, kAXWindowsAttribute) as? [AXUIElement],
                       let win = windows.first,
                       findSheet(in: win) == nil {
                        break
                    }
                    Thread.sleep(forTimeInterval: 0.05)
                }
            }
            if !wasSettingsRunning {
                app.hide()
            }
            if let saved = savedMouseLocation,
               let source = CGEventSource(stateID: .hidSystemState),
               let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: saved, mouseButton: .left) {
                move.post(tap: .cghidEventTap)
            }
        }

        guard let canvas = findArrangementView(in: sheet) else {
            throw ArrangeAutomationError.arrangementViewNotFound
        }
        let canvasRect = rectOf(canvas) ?? .zero

        let initialPair = try readLocalAndRemoteTiles(in: canvas)
        let prevSide: EdgeSide = initialPair.remote.rect.midX >= initialPair.local.rect.midX ? .right : .left
        let prevAnchorY = initialPair.remote.rect.minY + target.anchor.normalizedOffset * initialPair.remote.rect.height
        let prevFraction = (prevAnchorY - initialPair.local.rect.minY) / max(initialPair.local.rect.height, 1.0)
        let previousTarget = AlignmentTarget(
            side: prevSide,
            anchor: target.anchor,
            localFraction: prevFraction
        )

        var achievedFraction = prevFraction

        let local = initialPair.local.rect
        let remote = initialPair.remote.rect

        let desiredAnchorY = local.minY + target.localFraction * local.height
        let desiredRemoteMinY = desiredAnchorY - target.anchor.normalizedOffset * remote.height

        let desiredRemoteMidX: CGFloat = {
            switch target.side {
            case .right:
                return local.maxX + remote.width / 2.0 - 1.0
            case .left:
                return local.minX - remote.width / 2.0 + 1.0
            }
        }()

        let rawDX = desiredRemoteMidX - remote.midX
        let rawDY = desiredRemoteMinY - remote.minY

        // Pick a grab point inside the remote tile that maximizes headroom within Arrangement View.
        let marginY = min(14.0, remote.height * 0.25)
        let grabY: CGFloat = rawDY > 0 ? (remote.minY + marginY) : (remote.maxY - marginY)
        let startPt = CGPoint(x: remote.midX, y: grabY)
        var endPt = CGPoint(x: startPt.x + rawDX, y: startPt.y + rawDY)

        // Keep drag endpoint inside the Arrangement View bounds so macOS receives the drop.
        if canvasRect.width > 20 && canvasRect.height > 20 {
            let safe = canvasRect.insetBy(dx: 6, dy: 6)
            endPt.x = min(max(endPt.x, safe.minX), safe.maxX)
            endPt.y = min(max(endPt.y, safe.minY), safe.maxY)
        }

        let dx = endPt.x - startPt.x
        let dy = endPt.y - startPt.y

        if prevSide != target.side || hypot(dx, dy) >= 1.0 {
            // Bring System Settings frontmost right before synthesizing drag events.
            app.activate()
            if let windows = attr(appEl, kAXWindowsAttribute) as? [AXUIElement], let win = windows.first {
                AXUIElementPerformAction(win, kAXRaiseAction as CFString)
            }
            Thread.sleep(forTimeInterval: 0.12)

            try performSmoothDrag(from: startPt, to: endPt)
            Thread.sleep(forTimeInterval: 0.30)

            let after = try readLocalAndRemoteTiles(in: canvas)
            let afterAnchorY = after.remote.rect.minY + target.anchor.normalizedOffset * after.remote.rect.height
            achievedFraction = (afterAnchorY - after.local.rect.minY) / max(after.local.rect.height, 1.0)
        }

        return AlignmentOutcome(
            localName: initialPair.local.name,
            remoteName: initialPair.remote.name,
            previousTarget: previousTarget,
            achievedFraction: achievedFraction,
            requestedTarget: target
        )
    }

    // MARK: - System Settings navigation

    private func openDisplaysSettings() throws -> NSRunningApplication {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }

        let deadline = Date().addingTimeInterval(6.0)
        while Date() < deadline {
            if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == systemSettingsBundleID }) {
                app.activate()
                return app
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        throw ArrangeAutomationError.systemSettingsNotFound
    }

    private func openArrangeSheet(appEl: AXUIElement) throws -> AXUIElement {
        let deadline = Date().addingTimeInterval(6.0)
        var clickedArrange = false

        while Date() < deadline {
            if let windows = attr(appEl, kAXWindowsAttribute) as? [AXUIElement], let win = windows.first {
                if let sheet = findSheet(in: win), findArrangementView(in: sheet) != nil {
                    return sheet
                }

                if !clickedArrange, let btn = findButton(in: win, matching: { name in
                    name == "Arrange…" || name == "Arrange..." || name.hasPrefix("Arrange")
                }) {
                    AXUIElementPerformAction(btn, kAXPressAction as CFString)
                    clickedArrange = true
                    Thread.sleep(forTimeInterval: 0.25)
                    continue
                }
            }
            Thread.sleep(forTimeInterval: 0.12)
        }

        throw clickedArrange ? ArrangeAutomationError.arrangementViewNotFound : ArrangeAutomationError.arrangeButtonNotFound
    }

    private func readLocalAndRemoteTiles(in canvas: AXUIElement) throws -> (local: DisplayTile, remote: DisplayTile) {
        let tiles = findImageTiles(in: canvas)
        guard tiles.count >= 2 else {
            throw ArrangeAutomationError.notEnoughDisplays(found: tiles.count)
        }

        let computerName = (SCDynamicStoreCopyComputerName(nil, nil) as String?) ?? Host.current().localizedName ?? ""
        let normalizedLocal = normalizeName(computerName)

        let localIndex: Int? = tiles.firstIndex { tile in
            let n = normalizeName(tile.name)
            return n == normalizedLocal || (!normalizedLocal.isEmpty && (n.contains(normalizedLocal) || normalizedLocal.contains(n)))
        }

        guard let idx = localIndex else {
            throw ArrangeAutomationError.localDisplayNotMatched(
                localName: computerName,
                found: tiles.map(\.name)
            )
        }

        let localTile = tiles[idx]
        guard let remoteTile = tiles.enumerated().first(where: { $0.offset != idx })?.element else {
            throw ArrangeAutomationError.notEnoughDisplays(found: tiles.count)
        }
        return (localTile, remoteTile)
    }

    private func normalizeName(_ s: String) -> String {
        s.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    // MARK: - Mouse drag synthesis

    private func performSmoothDrag(from start: CGPoint, to end: CGPoint) throws {
        guard let source = CGEventSource(stateID: .hidSystemState) else {
            throw ArrangeAutomationError.dragFailed
        }

        func post(_ type: CGEventType, at point: CGPoint) throws {
            guard let ev = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
                throw ArrangeAutomationError.dragFailed
            }
            ev.post(tap: .cghidEventTap)
        }

        try post(.mouseMoved, at: start)
        Thread.sleep(forTimeInterval: 0.04)

        try post(.leftMouseDown, at: start)
        Thread.sleep(forTimeInterval: 0.06)

        let steps = 24
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let eased = t * t * (3.0 - 2.0 * t)
            let pt = CGPoint(
                x: start.x + (end.x - start.x) * eased,
                y: start.y + (end.y - start.y) * eased
            )
            try post(.leftMouseDragged, at: pt)
            Thread.sleep(forTimeInterval: 0.01)
        }

        Thread.sleep(forTimeInterval: 0.08)
        try post(.leftMouseUp, at: end)
    }

    // MARK: - AX helpers

    private func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(el, name as CFString, &value) == .success ? value : nil
    }

    private func rectOf(_ el: AXUIElement) -> CGRect? {
        guard let posVal = attr(el, kAXPositionAttribute),
              let sizeVal = attr(el, kAXSizeAttribute) else { return nil }
        var pt = CGPoint.zero
        var sz = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &pt),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &sz) else { return nil }
        return CGRect(origin: pt, size: sz)
    }

    private func findSheet(in root: AXUIElement) -> AXUIElement? {
        if let children = attr(root, kAXChildrenAttribute) as? [AXUIElement] {
            for c in children {
                if (attr(c, kAXRoleAttribute) as? String) == "AXSheet" {
                    return c
                }
            }
        }
        return nil
    }

    private func findArrangementView(in root: AXUIElement, depth: Int = 0) -> AXUIElement? {
        if depth > 12 { return nil }
        let role = attr(root, kAXRoleAttribute) as? String ?? ""
        let desc = attr(root, kAXDescriptionAttribute) as? String ?? ""
        if role == "AXGroup" && desc == "Arrangement View" {
            return root
        }
        if let children = attr(root, kAXChildrenAttribute) as? [AXUIElement] {
            for c in children {
                if let found = findArrangementView(in: c, depth: depth + 1) {
                    return found
                }
            }
        }
        return nil
    }

    private func findButton(in root: AXUIElement, depth: Int = 0, matching predicate: (String) -> Bool) -> AXUIElement? {
        if depth > 14 { return nil }
        let role = attr(root, kAXRoleAttribute) as? String ?? ""
        if role == "AXOutline" || role == "AXMenuBar" { return nil }
        if role == "AXButton" {
            let desc = attr(root, kAXDescriptionAttribute) as? String ?? ""
            let title = attr(root, kAXTitleAttribute) as? String ?? ""
            if predicate(desc) || predicate(title) {
                return root
            }
        }
        if let children = attr(root, kAXChildrenAttribute) as? [AXUIElement] {
            for c in children {
                if let found = findButton(in: c, depth: depth + 1, matching: predicate) {
                    return found
                }
            }
        }
        return nil
    }

    private func findImageTiles(in root: AXUIElement, depth: Int = 0) -> [DisplayTile] {
        if depth > 8 { return [] }
        var result: [DisplayTile] = []
        let role = attr(root, kAXRoleAttribute) as? String ?? ""
        if role == "AXImage", let rect = rectOf(root), rect.width > 10, rect.height > 10 {
            let desc = (attr(root, kAXDescriptionAttribute) as? String)
                ?? (attr(root, kAXTitleAttribute) as? String)
                ?? "Display"
            result.append(DisplayTile(element: root, name: desc, rect: rect))
        }
        if let children = attr(root, kAXChildrenAttribute) as? [AXUIElement] {
            for c in children {
                result.append(contentsOf: findImageTiles(in: c, depth: depth + 1))
            }
        }
        return result
    }
}
