import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var scrubFraction: CGFloat? = nil
    @State private var isScrubbing: Bool = false
    @State private var isHoveringStage: Bool = false
    @State private var hoveredPreset: EdgeSide? = nil
    @State private var isHoveringAlign: Bool = false

    @Namespace private var glassNS
    @Namespace private var actionNS

    /// Effective side shown in the optical preview (live-previews a hovered saved layout).
    private var previewSide: EdgeSide {
        if let hoveredPreset, let saved = viewModel.savedBySide[hoveredPreset], !isScrubbing {
            return saved.side
        }
        return viewModel.side
    }

    /// Effective anchor shown in the optical preview.
    private var previewAnchor: RemoteAnchor {
        if let hoveredPreset, let saved = viewModel.savedBySide[hoveredPreset], !isScrubbing {
            return saved.anchor
        }
        return viewModel.anchor
    }

    /// Effective top-down fraction shown in the optical preview.
    private var activeFraction: CGFloat {
        if let scrubFraction { return scrubFraction }
        if let hoveredPreset, let saved = viewModel.savedBySide[hoveredPreset] {
            return saved.localFraction
        }
        return viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction
    }

    private var hasPendingScrub: Bool {
        guard let scrubFraction else { return false }
        let baseline = viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction
        return abs(scrubFraction - baseline) > 0.008
    }

    var body: some View {
        VStack(spacing: 13) {
            cleanAlignmentPreview

            if !viewModel.isAccessibilityTrusted {
                accessibilityNotice
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }

            controlsCard

            if !viewModel.savedBySide.isEmpty {
                savedLayoutsBar
            }

            actionDock

            statusFeedback
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .frame(width: 396)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        scrubFraction = nil
                    }
                    viewModel.undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .help("Undo last alignment")
                .disabled(!viewModel.canUndo)
            }

            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.isAccessibilityTrusted ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text("\(Int(round(activeFraction * 100)))%")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .contentTransition(.numericText(value: activeFraction))
                }
                .padding(.horizontal, 6)
                .help(viewModel.isAccessibilityTrusted ? "Accessibility enabled" : "Accessibility permission needed")
            }
        }
        .navigationSubtitle(viewModel.lastConnectedPair ?? "Universal Control")
        .modifier(CleanToolbarBackground())
        .onAppear {
            viewModel.refreshTrust(prompt: false)
        }
        .onChange(of: viewModel.side) { _, _ in
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                scrubFraction = nil
            }
        }
        .onChange(of: viewModel.isApplying) { _, applying in
            if !applying {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    scrubFraction = nil
                }
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: previewSide)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: previewAnchor)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: activeFraction)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: hasPendingScrub)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: viewModel.isApplying)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isAccessibilityTrusted)
        .animation(.easeInOut(duration: 0.2), value: viewModel.statusMessage)
        .animation(.easeInOut(duration: 0.2), value: viewModel.errorMessage)
    }

    // MARK: - Clean Optical Alignment Preview (Zero clutter at rest, reactive hover)

    private var cleanAlignmentPreview: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                let imacW: CGFloat = 136
                let imacH: CGFloat = 92
                let mbpW: CGFloat = 96
                let mbpH: CGFloat = 60
                let gap: CGFloat = 20

                let totalW = imacW + gap + mbpW
                let startX = (w - totalW) / 2
                let imacX = previewSide == .right ? startX : (startX + mbpW + gap)
                let mbpX = previewSide == .right ? (imacX + imacW + gap) : startX

                let imacTop: CGFloat = 18
                let alignY = imacTop + activeFraction * imacH
                let rawMbpTop = alignY - previewAnchor.normalizedOffset * mbpH
                let mbpTop = min(max(rawMbpTop, 14), h - mbpH - 34)

                let seamX = previewSide == .right ? (imacX + imacW + gap / 2) : (mbpX + mbpW + gap / 2)
                let laserMinX = previewSide == .right ? (imacX + 16) : (mbpX + 8)
                let laserMaxX = previewSide == .right ? (mbpX + mbpW - 8) : (imacX + imacW - 16)

                let stageActive = isHoveringStage || isScrubbing || hoveredPreset != nil

                ZStack(alignment: .topLeading) {
                    RadialGradient(
                        colors: [
                            Color.cyan.opacity(isScrubbing ? 0.30 : (stageActive ? 0.22 : 0.15)),
                            Color.blue.opacity(0.05),
                            Color.clear
                        ],
                        center: UnitPoint(x: seamX / max(w, 1), y: alignY / max(h, 1)),
                        startRadius: 6,
                        endRadius: stageActive ? 200 : 170
                    )
                    .allowsHitTesting(false)

                    StageDotGrid()
                        .opacity(stageActive ? 0.72 : 0.50)
                        .allowsHitTesting(false)

                    // Local Mac miniature + subtle label
                    VStack(spacing: 4) {
                        MiniIMacView(edgeOnRight: previewSide == .right)
                            .frame(width: imacW, height: imacH + 14)
                        Text("This Mac")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(stageActive ? 0.8 : 0.6))
                    }
                    .position(x: imacX + imacW / 2, y: imacTop + (imacH + 14) / 2 + 8)
                    .allowsHitTesting(false)

                    // Linked Mac miniature + subtle label
                    VStack(spacing: 4) {
                        MiniMacBookView(isHighlighted: isScrubbing || hoveredPreset != nil)
                            .frame(width: mbpW + 10, height: mbpH + 9)
                            .scaleEffect(isScrubbing ? 1.04 : (stageActive ? 1.015 : 1.0))
                        Text("Linked Mac")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(stageActive ? 0.85 : 0.6))
                    }
                    .position(x: mbpX + mbpW / 2, y: mbpTop + (mbpH + 9) / 2 + 8)
                    .allowsHitTesting(false)

                    // Luminous horizontal alignment guide
                    Path { path in
                        path.move(to: CGPoint(x: laserMinX, y: alignY))
                        path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                    }
                    .stroke(
                        Color.cyan.opacity(isScrubbing ? 1.0 : (stageActive ? 0.92 : 0.82)),
                        style: StrokeStyle(lineWidth: isScrubbing ? 5 : (stageActive ? 4 : 3.5), lineCap: .round)
                    )
                    .blur(radius: isScrubbing ? 5 : 3.5)
                    .allowsHitTesting(false)

                    Path { path in
                        path.move(to: CGPoint(x: laserMinX, y: alignY))
                        path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                    }
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                    .allowsHitTesting(false)

                    // Precision crosshair reticle at the seam (wakes up on hover/scrub)
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.04, green: 0.08, blue: 0.15).opacity(0.9))
                            .frame(width: 19, height: 19)
                        Circle()
                            .stroke(Color.cyan, lineWidth: 1.8)
                            .frame(width: 19, height: 19)
                            .shadow(color: .cyan.opacity(0.95), radius: stageActive ? 8 : 5)
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: 1.5, height: 25)
                            .mask {
                                VStack(spacing: 9) {
                                    Rectangle().frame(height: 8)
                                    Rectangle().frame(height: 8)
                                }
                            }
                        Circle()
                            .fill(Color.white)
                            .frame(width: 4, height: 4)
                    }
                    .scaleEffect(isScrubbing ? 1.18 : (stageActive ? 1.08 : 1.0))
                    .position(x: seamX, y: alignY)
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            if !isScrubbing {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                                    isScrubbing = true
                                }
                            }
                            let f = (value.location.y - imacTop) / imacH
                            scrubFraction = min(max(f, 0.0), 1.0)
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                isScrubbing = false
                            }
                        }
                )
            }
            .frame(height: 158)

            // Transient Liquid Glass hint pill appears ONLY while hovering or scrubbing the stage
            if isHoveringStage || isScrubbing {
                HStack(spacing: 5) {
                    Image(systemName: isScrubbing ? "scope" : "arrow.up.and.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.cyan)
                    Text(isScrubbing
                         ? "\(previewAnchor.label) edge at \(Int(round(activeFraction * 100)))%"
                         : "Drag vertically to adjust · \(previewAnchor.label) edge")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .modifier(TransientStagePill())
                .padding(.bottom, 8)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.15, blue: 0.25),
                            Color(red: 0.05, green: 0.08, blue: 0.15)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(isHoveringStage ? 0.30 : 0.20), .white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onHover { hovering in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                isHoveringStage = hovering
            }
        }
    }

    // MARK: - Clear, Compact Controls Card (Liquid Glass grouped surface)

    private var controlsCard: some View {
        VStack(spacing: 10) {
            HStack {
                Label {
                    Text("Linked Mac")
                        .foregroundStyle(.primary.opacity(0.9))
                } icon: {
                    Image(systemName: "laptopcomputer")
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Picker("Linked Mac", selection: $viewModel.side) {
                    ForEach(EdgeSide.allCases) { side in
                        Text(side.label).tag(side)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }

            Divider()
                .opacity(0.35)

            HStack {
                Label {
                    Text("Match Edge")
                        .foregroundStyle(.primary.opacity(0.9))
                } icon: {
                    Image(systemName: "scope")
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Picker("Match Edge", selection: $viewModel.anchor) {
                    ForEach(RemoteAnchor.allCases) { anchor in
                        Text(anchor.label).tag(anchor)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .modifier(GlassCardSurface(cornerRadius: 14, interactive: false))
    }

    // MARK: - Accessibility Notice

    private var accessibilityNotice: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.app.fill")
                .font(.system(size: 17))
                .foregroundStyle(.orange)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text("Accessibility Required")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Allow once to adjust Displays → Arrange.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button("Grant") {
                viewModel.requestAccessibility()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.orange.opacity(colorScheme == .dark ? 0.30 : 0.22), lineWidth: 0.75)
        )
    }

    // MARK: - Saved Layouts Strip (Interactive Liquid Glass with live hover lift & preview)

    private var savedLayoutsBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SAVED LAYOUTS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                if hoveredPreset != nil {
                    Text("Previewing · Click to apply")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 3)

            glassContainer(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(EdgeSide.allCases) { side in
                        if let saved = viewModel.savedBySide[side] {
                            let isHovered = hoveredPreset == side
                            let isCurrent = viewModel.side == side
                            Button {
                                viewModel.applySaved(for: side)
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: side == .left ? "rectangle.lefthalf.inset.filled" : "rectangle.righthalf.inset.filled")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(isHovered || isCurrent ? Color.accentColor : Color.secondary)
                                        .scaleEffect(isHovered ? 1.12 : 1.0)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Mac on \(side.label)")
                                            .font(.system(size: 12, weight: .semibold))
                                        Text("\(saved.anchor.label) edge · \(Int(round(saved.localFraction * 100)))%")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(isHovered ? Color.accentColor : Color.secondary.opacity(0.45))
                                        .offset(x: isHovered ? 2 : 0, y: isHovered ? -2 : 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .modifier(InteractiveGlassCard(id: "preset-\(side.rawValue)", namespace: glassNS))
                            .scaleEffect(isHovered ? 1.015 : 1.0)
                            .onHover { hovering in
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                    hoveredPreset = hovering ? side : nil
                                }
                            }
                            .disabled(viewModel.isApplying)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Primary Action Dock (Morphing Liquid Glass with tactile hover)

    private var actionDock: some View {
        glassContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    viewModel.startAlignment()
                } label: {
                    HStack(spacing: 7) {
                        if viewModel.isApplying {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "scope")
                                .font(.system(size: 14, weight: .semibold))
                                .rotationEffect(.degrees(isHoveringAlign ? 45 : 0))
                        }
                        Text(viewModel.isApplying ? "Applying…" : "Align with Crosshair")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .modifier(LiquidActionButton(prominent: !hasPendingScrub, id: "primaryAlign", namespace: actionNS))
                .controlSize(.large)
                .scaleEffect(isHoveringAlign && !viewModel.isApplying ? 1.015 : 1.0)
                .onHover { hovering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        isHoveringAlign = hovering
                    }
                }
                .disabled(viewModel.isApplying)
                .keyboardShortcut(.return, modifiers: [])

                if hasPendingScrub, let scrubbed = scrubFraction {
                    Button {
                        viewModel.applyPreview(fraction: scrubbed)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12.5, weight: .bold))
                            Text("Apply \(Int(round(scrubbed * 100)))%")
                                .font(.system(size: 13, weight: .semibold))
                                .contentTransition(.numericText(value: scrubbed))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                    }
                    .modifier(LiquidActionButton(prominent: true, id: "applyScrub", namespace: actionNS, morph: true))
                    .controlSize(.large)
                    .disabled(viewModel.isApplying)

                    Button {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
                            scrubFraction = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 4)
                    }
                    .help("Reset preview")
                    .modifier(LiquidActionButton(prominent: false, id: "resetScrub", namespace: actionNS, morph: true))
                    .controlSize(.large)
                }
            }
        }
    }

    // MARK: - Status Feedback

    @ViewBuilder
    private var statusFeedback: some View {
        if let error = viewModel.errorMessage {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.red.opacity(0.09)))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if !viewModel.statusMessage.isEmpty {
            HStack(spacing: 7) {
                Image(systemName: viewModel.isApplying ? "sparkles" : "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(viewModel.isApplying ? Color.accentColor : Color.green)
                Text(viewModel.statusMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.045)))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Liquid Glass Container Helper

    @ViewBuilder
    private func glassContainer<Content: View>(spacing: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

// MARK: - Native macOS 26+ Liquid Glass Modifiers

private struct CleanToolbarBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content
        }
    }
}

private struct TransientStagePill: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: .capsule)
                .environment(\.colorScheme, .dark)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
        }
    }
}

private struct GlassCardSurface: ViewModifier {
    var cornerRadius: CGFloat
    var interactive: Bool
    var tint: Color? = nil

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            content.glassEffect(base, in: .rect(cornerRadius: cornerRadius, style: .continuous))
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.75))
        }
    }
}

private struct InteractiveGlassCard: ViewModifier {
    var id: String
    var namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14, style: .continuous))
                .glassEffectID(id, in: namespace)
        } else {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.75))
        }
    }
}

private struct LiquidActionButton: ViewModifier {
    var prominent: Bool
    var id: String
    var namespace: Namespace.ID
    var morph: Bool = false

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                let styled = content
                    .buttonStyle(.glassProminent)
                    .glassEffectID(id, in: namespace)
                if morph {
                    styled.glassEffectTransition(.matchedGeometry)
                } else {
                    styled
                }
            } else {
                let styled = content
                    .buttonStyle(.glass)
                    .glassEffectID(id, in: namespace)
                if morph {
                    styled.glassEffectTransition(.matchedGeometry)
                } else {
                    styled
                }
            }
        } else {
            if prominent {
                content.buttonStyle(.borderedProminent)
            } else {
                content.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Miniature Optical Stage Visuals

private struct StageDotGrid: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 16
            var x: CGFloat = 14
            while x < size.width - 10 {
                var y: CGFloat = 14
                while y < size.height - 10 {
                    let rect = CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.14)))
                    y += step
                }
                x += step
            }
        }
    }
}

private struct MiniIMacView: View {
    var edgeOnRight: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.17, green: 0.26, blue: 0.41), Color(red: 0.09, green: 0.14, blue: 0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.white.opacity(0.12))
                            .frame(height: 6)
                    }
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.24), Color.white.opacity(0.14)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 14)
                    }
                    .overlay(alignment: edgeOnRight ? .trailing : .leading) {
                        VStack(spacing: 6) {
                            ForEach(0..<7, id: \.self) { i in
                                Capsule()
                                    .fill(Color.cyan.opacity(i % 2 == 0 ? 0.55 : 0.28))
                                    .frame(width: i % 2 == 0 ? 7 : 4, height: 1.5)
                            }
                        }
                        .padding(.horizontal, 5)
                        .padding(.bottom, 10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.white.opacity(0.32), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            }

            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.white.opacity(0.28))
                    .frame(width: 28, height: 11)
                Capsule()
                    .fill(.white.opacity(0.42))
                    .frame(width: 44, height: 3)
            }
        }
    }
}

private struct MiniMacBookView: View {
    var isHighlighted: Bool = false

    var body: some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.13, green: 0.30, blue: 0.46), Color(red: 0.08, green: 0.17, blue: 0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(.white.opacity(0.14))
                        .frame(height: 5)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isHighlighted ? Color.cyan.opacity(0.85) : Color.white.opacity(0.35), lineWidth: isHighlighted ? 1.5 : 1)
                )
                .padding(.horizontal, 5)
                .shadow(color: isHighlighted ? Color.cyan.opacity(0.3) : Color.black.opacity(0.35), radius: 8, y: 4)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white.opacity(0.25)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: 4)
        }
    }
}
