import AppKit
import SwiftUI

@MainActor
final class CrosshairOverlayController {
    private var window: OverlayWindow?
    private var overlayView: CrosshairOverlayView?
    private var onConfirm: ((AlignmentTarget) -> Void)?
    private var onCancel: (() -> Void)?

    var isVisible: Bool { window != nil }

    func show(
        initialTarget: AlignmentTarget,
        onConfirm: @escaping (AlignmentTarget) -> Void,
        onCancel: @escaping () -> Void
    ) {
        close()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            onCancel()
            return
        }

        self.onConfirm = onConfirm
        self.onCancel = onCancel

        let frame = screen.frame
        let win = OverlayWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.setFrame(frame, display: true)
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        win.backgroundColor = .clear
        win.isOpaque = false
        win.hasShadow = false
        win.ignoresMouseEvents = false
        win.acceptsMouseMovedEvents = true
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let view = CrosshairOverlayView(frame: NSRect(origin: .zero, size: frame.size), target: initialTarget)
        view.onConfirm = { [weak self] target in
            self?.finishConfirm(target)
        }
        view.onCancel = { [weak self] in
            self?.finishCancel()
        }

        win.contentView = view
        self.window = win
        self.overlayView = view

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(view)
    }

    func close() {
        window?.orderOut(nil)
        window = nil
        overlayView = nil
        onConfirm = nil
        onCancel = nil
    }

    private func finishConfirm(_ target: AlignmentTarget) {
        let cb = onConfirm
        close()
        cb?(target)
    }

    private func finishCancel() {
        let cb = onCancel
        close()
        cb?()
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class OverlayHUDState: ObservableObject {
    @Published var target: AlignmentTarget

    init(target: AlignmentTarget) {
        self.target = target
    }
}

private struct OverlayHUDView: View {
    @ObservedObject var state: OverlayHUDState

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "scope")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.cyan)
                Text("Align guide with the **\(state.target.anchor.label.lowercased())** edge of your linked Mac")
                    .font(.system(size: 14.5, weight: .medium))
                Text(String(format: "%.1f%%", state.target.localFraction * 100.0))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.cyan)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.cyan.opacity(0.16)))
            }

            HStack(spacing: 12) {
                keyHint("↑↓", "Nudge")
                keyHint("←→", state.target.side.label)
                keyHint("T C B", state.target.anchor.label)
                keyHint("Click / ⏎", "Apply")
                keyHint("Esc", "Cancel")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .modifier(HUDGlassModifier())
    }

    private func keyHint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(.white.opacity(0.14))
                )
            Text(label)
        }
    }
}

private struct HUDGlassModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.white.opacity(0.2), lineWidth: 1)
                )
        }
    }
}

private final class CrosshairOverlayView: NSView {
    private let hudState: OverlayHUDState
    private let hudHostingView: NSHostingView<OverlayHUDView>

    var target: AlignmentTarget {
        didSet {
            target.localFraction = min(max(target.localFraction, 0.0), 1.0)
            hudState.target = target
            needsDisplay = true
        }
    }

    var onConfirm: ((AlignmentTarget) -> Void)?
    var onCancel: (() -> Void)?

    private var trackingArea: NSTrackingArea?

    init(frame: NSRect, target: AlignmentTarget) {
        self.target = target
        self.hudState = OverlayHUDState(target: target)
        self.hudHostingView = NSHostingView(rootView: OverlayHUDView(state: hudState))
        super.init(frame: frame)

        hudHostingView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hudHostingView)
        NSLayoutConstraint.activate([
            hudHostingView.centerXAnchor.constraint(equalTo: centerXAnchor),
            hudHostingView.topAnchor.constraint(equalTo: topAnchor, constant: 64)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    // Ensure mouse clicks anywhere (even over the HUD) go straight to this overlay view.
    override func hitTest(_ point: NSPoint) -> NSView? {
        self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard bounds.height > 1 else { return }
        let fraction = 1.0 - (pt.y / bounds.height)
        target.localFraction = min(max(fraction, 0.0), 1.0)
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.height > 1 {
            let fraction = 1.0 - (pt.y / bounds.height)
            target.localFraction = min(max(fraction, 0.0), 1.0)
        }
        onConfirm?(target)
    }

    override func scrollWheel(with event: NSEvent) {
        guard bounds.height > 1 else { return }
        let delta = event.scrollingDeltaY
        let scale: CGFloat = event.hasPreciseScrollingDeltas ? 0.5 : 8.0
        let deltaFraction = (delta * scale) / bounds.height
        target.localFraction = min(max(target.localFraction + deltaFraction, 0.0), 1.0)
    }

    override func keyDown(with event: NSEvent) {
        let stepPoints: CGFloat = {
            if event.modifierFlags.contains(.shift) { return 12.0 }
            if event.modifierFlags.contains(.option) { return 1.0 }
            return 3.0
        }()
        let stepFraction = bounds.height > 1 ? stepPoints / bounds.height : 0.005

        switch event.keyCode {
        case 53: // Esc
            onCancel?()
        case 36, 76: // Return / Enter
            onConfirm?(target)
        case 49: // Space -> center
            target.localFraction = 0.5
        case 126: // Up arrow
            target.localFraction -= stepFraction
        case 125: // Down arrow
            target.localFraction += stepFraction
        case 123: // Left arrow
            target.side = .left
        case 124: // Right arrow
            target.side = .right
        default:
            if let chars = event.charactersIgnoringModifiers?.lowercased() {
                switch chars {
                case "t": target.anchor = .top
                case "c": target.anchor = .center
                case "b": target.anchor = .bottom
                default: break
                }
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Subtle vignette dim so the physical display edge remains effortless to read.
        NSColor.black.withAlphaComponent(0.14).setFill()
        bounds.fill()

        let y = bounds.height * (1.0 - target.localFraction)
        let isRight = target.side == .right
        let edgeX: CGFloat = isRight ? bounds.maxX : bounds.minX
        let inwardDir: CGFloat = isRight ? -1.0 : 1.0

        // Soft glowing edge accent rail
        let stripWidth: CGFloat = 3.0
        let stripX = isRight ? bounds.maxX - stripWidth : bounds.minX
        NSColor.systemCyan.withAlphaComponent(0.32).setFill()
        NSRect(x: stripX, y: 0, width: stripWidth, height: bounds.height).fill()

        // Precision ruler ticks near the crosshair along the active screen edge
        for offset in stride(from: -120, through: 120, by: 12) {
            if offset == 0 { continue }
            let ty = y + CGFloat(offset)
            if ty < 8 || ty > bounds.maxY - 8 { continue }
            let isMajor = offset % 36 == 0
            let distFade = max(0.12, 1.0 - abs(CGFloat(offset)) / 135.0)
            let tickLen: CGFloat = isMajor ? 14.0 : 7.0
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: edgeX + inwardDir * 5.0, y: ty))
            tick.line(to: NSPoint(x: edgeX + inwardDir * (5.0 + tickLen), y: ty))
            tick.lineWidth = isMajor ? 1.75 : 1.0
            tick.lineCapStyle = .round
            NSColor.systemCyan.withAlphaComponent(0.65 * distFade).setStroke()
            tick.stroke()
        }

        // Luminous horizontal laser line extending inward from the edge
        let guideLength: CGFloat = 280.0
        let guideStart = NSPoint(x: edgeX, y: y)
        let guideEnd = NSPoint(x: edgeX + inwardDir * guideLength, y: y)

        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = NSColor.systemCyan.withAlphaComponent(0.9)
        glow.shadowBlurRadius = 10
        glow.shadowOffset = .zero
        glow.set()

        let cyanPath = NSBezierPath()
        cyanPath.move(to: guideStart)
        cyanPath.line(to: guideEnd)
        cyanPath.lineWidth = 4.5
        cyanPath.lineCapStyle = .round
        NSColor.systemCyan.withAlphaComponent(0.85).setStroke()
        cyanPath.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let corePath = NSBezierPath()
        corePath.move(to: guideStart)
        corePath.line(to: guideEnd)
        corePath.lineWidth = 2.0
        corePath.lineCapStyle = .round
        NSColor.white.setStroke()
        corePath.stroke()

        // Precision circular reticle near the edge
        let reticleX = edgeX + inwardDir * 20.0
        let reticleR: CGFloat = 13.0
        let circleRect = NSRect(x: reticleX - reticleR, y: y - reticleR, width: reticleR * 2, height: reticleR * 2)
        let circle = NSBezierPath(ovalIn: circleRect)
        NSColor.black.withAlphaComponent(0.58).setFill()
        circle.fill()
        circle.lineWidth = 2.0
        NSColor.systemCyan.setStroke()
        circle.stroke()

        // Vertical reticle arms
        let armPath = NSBezierPath()
        armPath.move(to: NSPoint(x: reticleX, y: y + 6))
        armPath.line(to: NSPoint(x: reticleX, y: y + 24))
        armPath.move(to: NSPoint(x: reticleX, y: y - 6))
        armPath.line(to: NSPoint(x: reticleX, y: y - 24))
        armPath.lineWidth = 2.0
        armPath.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.95).setStroke()
        armPath.stroke()

        // Center dot
        let dotRect = NSRect(x: reticleX - 3, y: y - 3, width: 6, height: 6)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: dotRect).fill()

        // Edge pointer triangle flush with physical bezel
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: edgeX, y: y))
        arrow.line(to: NSPoint(x: edgeX + inwardDir * 8.0, y: y + 5.0))
        arrow.line(to: NSPoint(x: edgeX + inwardDir * 8.0, y: y - 5.0))
        arrow.close()
        NSColor.systemCyan.setFill()
        arrow.fill()
    }
}
