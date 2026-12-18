import AppKit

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

private final class CrosshairOverlayView: NSView {
    var target: AlignmentTarget {
        didSet {
            target.localFraction = min(max(target.localFraction, 0.0), 1.0)
            needsDisplay = true
        }
    }

    var onConfirm: ((AlignmentTarget) -> Void)?
    var onCancel: (() -> Void)?

    private var trackingArea: NSTrackingArea?

    init(frame: NSRect, target: AlignmentTarget) {
        self.target = target
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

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
        // AppKit y=0 is bottom; top-down fraction=0 is top.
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

        // Subtle dim so the physical screen edge stays easy to see.
        NSColor.black.withAlphaComponent(0.16).setFill()
        bounds.fill()

        let y = bounds.height * (1.0 - target.localFraction)
        let isRight = target.side == .right
        let edgeX: CGFloat = isRight ? bounds.maxX : bounds.minX
        let inwardDir: CGFloat = isRight ? -1.0 : 1.0

        // Subtle vertical edge highlight strip so you can see the exact bezel boundary.
        let stripWidth: CGFloat = 4.0
        let stripX = isRight ? bounds.maxX - stripWidth : bounds.minX
        NSColor.systemCyan.withAlphaComponent(0.35).setFill()
        NSRect(x: stripX, y: 0, width: stripWidth, height: bounds.height).fill()

        // High-contrast horizontal guide line extending inward from the edge.
        let guideLength: CGFloat = 240.0
        let guideStart = NSPoint(x: edgeX, y: y)
        let guideEnd = NSPoint(x: edgeX + inwardDir * guideLength, y: y)

        // Outer dark halo for contrast on bright wallpapers/windows.
        let shadowPath = NSBezierPath()
        shadowPath.move(to: guideStart)
        shadowPath.line(to: guideEnd)
        shadowPath.lineWidth = 5.0
        NSColor.black.withAlphaComponent(0.7).setStroke()
        shadowPath.stroke()

        // Crisp bright laser line.
        let linePath = NSBezierPath()
        linePath.move(to: guideStart)
        linePath.line(to: guideEnd)
        linePath.lineWidth = 2.0
        NSColor.white.setStroke()
        linePath.stroke()

        // Edge crosshair tick right at the physical display edge.
        let tickRadius: CGFloat = 24.0
        let tickX = edgeX + inwardDir * 14.0

        let tickShadow = NSBezierPath()
        tickShadow.move(to: NSPoint(x: tickX, y: y - tickRadius))
        tickShadow.line(to: NSPoint(x: tickX, y: y + tickRadius))
        tickShadow.lineWidth = 4.0
        NSColor.black.withAlphaComponent(0.7).setStroke()
        tickShadow.stroke()

        let tickPath = NSBezierPath()
        tickPath.move(to: NSPoint(x: tickX, y: y - tickRadius))
        tickPath.line(to: NSPoint(x: tickX, y: y + tickRadius))
        tickPath.lineWidth = 2.0
        NSColor.systemCyan.setStroke()
        tickPath.stroke()

        // Glowing target circle near the edge.
        let circleRadius: CGFloat = 8.0
        let circleRect = NSRect(
            x: tickX - circleRadius,
            y: y - circleRadius,
            width: circleRadius * 2,
            height: circleRadius * 2
        )
        let circle = NSBezierPath(ovalIn: circleRect)
        NSColor.black.withAlphaComponent(0.65).setFill()
        circle.fill()
        circle.lineWidth = 2.0
        NSColor.systemCyan.setStroke()
        circle.stroke()

        // Edge pointer triangle pointing directly out toward the adjacent Mac.
        let arrow = NSBezierPath()
        let arrowTipX = edgeX
        let arrowBaseX = edgeX + inwardDir * 10.0
        arrow.move(to: NSPoint(x: arrowTipX, y: y))
        arrow.line(to: NSPoint(x: arrowBaseX, y: y + 6.0))
        arrow.line(to: NSPoint(x: arrowBaseX, y: y - 6.0))
        arrow.close()
        NSColor.systemCyan.setFill()
        arrow.fill()

        // Inline label next to the guide line.
        let pct = String(format: "%.1f%%", target.localFraction * 100.0)
        let badgeText = "\(target.anchor.label.uppercased()) of linked Mac  ·  \(pct)"
        drawBadge(text: badgeText, nearEdgeX: edgeX + inwardDir * 44.0, y: y, alignRight: isRight)

        // Centered floating HUD card.
        drawHUD()
    }

    private func drawBadge(text: String, nearEdgeX: CGFloat, y: CGFloat, alignRight: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let textSize = str.size()
        let padX: CGFloat = 10
        let padY: CGFloat = 5
        let boxW = textSize.width + padX * 2
        let boxH = textSize.height + padY * 2

        let boxX = alignRight ? (nearEdgeX - boxW) : nearEdgeX
        var boxY = y + 14.0
        if boxY + boxH > bounds.maxY - 24.0 {
            boxY = y - 14.0 - boxH
        }
        let rect = NSRect(x: boxX, y: boxY, width: boxW, height: boxH)
        let bg = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
        NSColor.black.withAlphaComponent(0.8).setFill()
        bg.fill()
        NSColor.white.withAlphaComponent(0.22).setStroke()
        bg.lineWidth = 1
        bg.stroke()

        str.draw(at: NSPoint(x: rect.minX + padX, y: rect.minY + padY))
    }

    private func drawHUD() {
        let title = "Line up the guide with the \(target.anchor.label.uppercased()) edge of your other Mac"
        let subtitle = "Move mouse or ↑↓ to nudge (⌥ fine, ⇧ fast)  ·  ←→ switch side (\(target.side.label))  ·  T/C/B anchor  ·  Click or Return to apply  ·  Esc to cancel"

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.78)
        ]

        let titleStr = NSAttributedString(string: title, attributes: titleAttrs)
        let subStr = NSAttributedString(string: subtitle, attributes: subAttrs)
        let titleSize = titleStr.size()
        let subSize = subStr.size()

        let padX: CGFloat = 22
        let padY: CGFloat = 14
        let spacing: CGFloat = 6
        let boxW = max(titleSize.width, subSize.width) + padX * 2
        let boxH = titleSize.height + subSize.height + spacing + padY * 2

        let rect = NSRect(
            x: bounds.midX - boxW / 2,
            y: bounds.maxY - 120 - boxH,
            width: boxW,
            height: boxH
        )
        let bg = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
        NSColor.black.withAlphaComponent(0.82).setFill()
        bg.fill()
        NSColor.white.withAlphaComponent(0.18).setStroke()
        bg.lineWidth = 1
        bg.stroke()

        titleStr.draw(at: NSPoint(
            x: rect.midX - titleSize.width / 2,
            y: rect.maxY - padY - titleSize.height
        ))
        subStr.draw(at: NSPoint(
            x: rect.midX - subSize.width / 2,
            y: rect.minY + padY
        ))
    }
}
