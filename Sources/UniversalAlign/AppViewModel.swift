import AppKit
import Combine
import Foundation

@MainActor
final class AppViewModel: ObservableObject {
    @Published var side: EdgeSide = .right
    @Published var anchor: RemoteAnchor = .top
    @Published var lastFraction: CGFloat = 0.5
    @Published var isAccessibilityTrusted: Bool = DisplaysArrangeAutomator.isAccessibilityTrusted(prompt: false)
    @Published var isApplying: Bool = false
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var lastConnectedPair: String?
    @Published var savedBySide: [EdgeSide: AlignmentTarget] = [:]
    @Published private(set) var undoStack: [AlignmentTarget] = []

    private let overlay = CrosshairOverlayController()
    private let automator = DisplaysArrangeAutomator()
    private var trustTimer: Timer?

    private let savedKey = "UniversalAlign.savedBySide.v1"

    var canUndo: Bool { !undoStack.isEmpty && !isApplying }

    init() {
        loadSaved()
        startTrustPolling()
    }

    func refreshTrust(prompt: Bool = false) {
        isAccessibilityTrusted = DisplaysArrangeAutomator.isAccessibilityTrusted(prompt: prompt)
        if isAccessibilityTrusted {
            stopTrustPolling()
        } else {
            startTrustPolling()
        }
    }

    func requestAccessibility() {
        refreshTrust(prompt: true)
        if !isAccessibilityTrusted {
            DisplaysArrangeAutomator.openAccessibilitySettings()
        }
    }

    func startAlignment() {
        refreshTrust(prompt: false)
        guard isAccessibilityTrusted else {
            errorMessage = "Grant Accessibility access first so Universal Align can move the tile in System Settings → Displays."
            requestAccessibility()
            return
        }
        guard !isApplying else { return }

        errorMessage = nil
        statusMessage = ""

        let initial = AlignmentTarget(
            side: side,
            anchor: anchor,
            localFraction: savedBySide[side]?.localFraction ?? lastFraction
        )

        overlay.show(
            initialTarget: initial,
            onConfirm: { [weak self] chosen in
                guard let self else { return }
                self.side = chosen.side
                self.anchor = chosen.anchor
                self.lastFraction = chosen.localFraction
                self.apply(target: chosen, recordUndo: true, savePreset: true)
            },
            onCancel: { [weak self] in
                self?.statusMessage = "Cancelled."
            }
        )
    }

    func applySaved(for side: EdgeSide) {
        guard let preset = savedBySide[side] else { return }
        self.side = preset.side
        self.anchor = preset.anchor
        self.lastFraction = preset.localFraction
        apply(target: preset, recordUndo: true, savePreset: false)
    }

    func applyPreview(fraction: CGFloat) {
        let clamped = min(max(fraction, 0.0), 1.0)
        self.lastFraction = clamped
        let target = AlignmentTarget(side: side, anchor: anchor, localFraction: clamped)
        apply(target: target, recordUndo: true, savePreset: true)
    }

    func undo() {
        guard let previous = undoStack.last else { return }
        undoStack.removeLast()
        apply(target: previous, recordUndo: false, savePreset: false)
    }

    private func apply(target: AlignmentTarget, recordUndo: Bool, savePreset: Bool) {
        refreshTrust(prompt: false)
        guard isAccessibilityTrusted else {
            errorMessage = ArrangeAutomationError.accessibilityNotGranted.localizedDescription
            return
        }

        isApplying = true
        errorMessage = nil
        statusMessage = "Updating System Settings → Displays…"

        let automator = self.automator
        Task.detached(priority: .userInitiated) {
            do {
                let outcome = try automator.apply(target: target)
                await MainActor.run {
                    self.isApplying = false
                    self.lastConnectedPair = "\(outcome.localName) ↔ \(outcome.remoteName)"
                    let moved = abs(outcome.achievedFraction - outcome.previousTarget.localFraction) > 0.01 || outcome.previousTarget.side != target.side
                    let offTarget = abs(outcome.achievedFraction - target.localFraction) > 0.05
                    if !moved && offTarget {
                        self.errorMessage = "Universal Control didn't move yet (it may still be syncing the previous change). Wait a few seconds and try again."
                        self.statusMessage = ""
                    } else {
                        if recordUndo {
                            self.undoStack.append(outcome.previousTarget)
                        }
                        if savePreset {
                            self.savedBySide[target.side] = target
                            self.persistSaved()
                        }
                        let pct = String(format: "%.1f%%", outcome.achievedFraction * 100.0)
                        self.statusMessage = "Aligned \(target.anchor.label.lowercased()) of \(outcome.remoteName) to \(pct) on \(target.side.label.lowercased()) edge."
                    }
                    NSApp.activate(ignoringOtherApps: true)
                }
            } catch {
                await MainActor.run {
                    self.isApplying = false
                    self.errorMessage = error.localizedDescription
                    self.statusMessage = ""
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }
    }

    private func startTrustPolling() {
        guard trustTimer == nil, !isAccessibilityTrusted else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshTrust(prompt: false)
            }
        }
    }

    private func stopTrustPolling() {
        trustTimer?.invalidate()
        trustTimer = nil
    }

    private func loadSaved() {
        guard let data = UserDefaults.standard.data(forKey: savedKey),
              let decoded = try? JSONDecoder().decode([String: AlignmentTarget].self, from: data) else {
            return
        }
        var map: [EdgeSide: AlignmentTarget] = [:]
        for (k, v) in decoded {
            if let side = EdgeSide(rawValue: k) {
                map[side] = v
            }
        }
        savedBySide = map
    }

    private func persistSaved() {
        var raw: [String: AlignmentTarget] = [:]
        for (k, v) in savedBySide {
            raw[k.rawValue] = v
        }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: savedKey)
        }
    }
}
