import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    @State private var scrubFraction: CGFloat? = nil
    @State private var isScrubbing: Bool = false
    @State private var hoveredPreset: EdgeSide? = nil

    @Namespace private var glassNS
    @Namespace private var actionNS

    private var activeFraction: CGFloat {
        if let scrubFraction { return scrubFraction }
        return viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction
    }

    private var hasPendingScrub: Bool {
        guard let scrubFraction else { return false }
        let baseline = viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction
        return abs(scrubFraction - baseline) > 0.008
    }

    private var helperExplanation: String {
        "Line up the crosshair on this Mac with the \(viewModel.anchor.label.lowercased()) edge of your linked Mac on the \(viewModel.side.label.lowercased())."
    }

    var body: some View {
        VStack(spacing: 14) {
            // 1. Clean, pure visualization — shows the two displays and alignment line with zero control clutter.
            cleanAlignmentPreview

            // 2. Inline native notice when Accessibility permission is needed.
            if !viewModel.isAccessibilityTrusted {
                accessibilityNotice
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }

            // 3. Clear, self-explanatory native macOS labeled controls + one-line explanation.
            labeledControlsSection

            // 4. Quick one-click saved layouts (interactive Liquid Glass capsules).
            if !viewModel.savedBySide.isEmpty {
                savedLayoutsBar
            }

            // 5. Morphing Liquid Glass primary action dock.
            actionDock

            // 6. Transient status / error feedback.
            statusFeedback
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 16)
        .frame(width: 404)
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
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: viewModel.side)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: viewModel.anchor)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: hasPendingScrub)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: viewModel.isApplying)
        .animation(.easeInOut(duration: 0.22), value: viewModel.isAccessibilityTrusted)
        .animation(.easeInOut(duration: 0.22), value: viewModel.statusMessage)
        .animation(.easeInOut(duration: 0.22), value: viewModel.errorMessage)
    }

    // MARK: - Clean Display Visualization (Pure Content Layer)

    private var cleanAlignmentPreview: some View {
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
            let imacX = viewModel.side == .right ? startX : (startX + mbpW + gap)
            let mbpX = viewModel.side == .right ? (imacX + imacW + gap) : startX

            let imacTop: CGFloat = 20
            let alignY = imacTop + activeFraction * imacH
            let rawMbpTop = alignY - viewModel.anchor.normalizedOffset * mbpH
            let mbpTop = min(max(rawMbpTop, 14), h - mbpH - 36)

            let seamX = viewModel.side == .right ? (imacX + imacW + gap / 2) : (mbpX + mbpW + gap / 2)
            let laserMinX = viewModel.side == .right ? (imacX + 16) : (mbpX + 8)
            let laserMaxX = viewModel.side == .right ? (mbpX + mbpW - 8) : (imacX + imacW - 16)

            ZStack(alignment: .topLeading) {
                RadialGradient(
                    colors: [
                        Color.cyan.opacity(isScrubbing ? 0.26 : 0.16),
                        Color.blue.opacity(0.05),
                        Color.clear
                    ],
                    center: UnitPoint(x: seamX / max(w, 1), y: alignY / max(h, 1)),
                    startRadius: 6,
                    endRadius: 180
                )
                .allowsHitTesting(false)

                StageDotGrid()
                    .opacity(0.55)
                    .allowsHitTesting(false)

                // Local Mac miniature + subtle label
                VStack(spacing: 5) {
                    MiniIMacView(edgeOnRight: viewModel.side == .right)
                        .frame(width: imacW, height: imacH + 14)
                    Text("This Mac")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .position(x: imacX + imacW / 2, y: imacTop + (imacH + 14) / 2 + 8)
                .allowsHitTesting(false)

                // Linked Mac miniature + subtle label
                VStack(spacing: 5) {
                    MiniMacBookView(isHighlighted: isScrubbing)
                        .frame(width: mbpW + 10, height: mbpH + 9)
                        .scaleEffect(isScrubbing ? 1.03 : 1.0)
                    Text("Linked Mac")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .position(x: mbpX + mbpW / 2, y: mbpTop + (mbpH + 9) / 2 + 8)
                .allowsHitTesting(false)

                // Luminous horizontal alignment guide
                Path { path in
                    path.move(to: CGPoint(x: laserMinX, y: alignY))
                    path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                }
                .stroke(Color.cyan.opacity(isScrubbing ? 1.0 : 0.85), style: StrokeStyle(lineWidth: isScrubbing ? 5 : 3.5, lineCap: .round))
                .blur(radius: isScrubbing ? 5 : 3.5)
                .allowsHitTesting(false)

                Path { path in
                    path.move(to: CGPoint(x: laserMinX, y: alignY))
                    path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                }
                .stroke(Color.white, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .allowsHitTesting(false)

                // Precision crosshair reticle at the seam
                ZStack {
                    Circle()
                        .fill(Color(red: 0.04, green: 0.08, blue: 0.15).opacity(0.9))
                        .frame(width: 19, height: 19)
                    Circle()
                        .stroke(Color.cyan, lineWidth: 1.8)
                        .frame(width: 19, height: 19)
                        .shadow(color: .cyan.opacity(0.9), radius: isScrubbing ? 8 : 5)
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
                .scaleEffect(isScrubbing ? 1.15 : 1.0)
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
                        colors: [.white.opacity(0.22), .white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .help("Drag vertically to preview alignment height")
    }

    // MARK: - Clear Labeled Controls (Native macOS Content Layer — zero ambiguity)

    private var labeledControlsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 10) {
                HStack {
                    Text("Linked Mac is on")
                        .font(.system(size: 13))
                    Spacer()
                    Picker("Linked Mac is on", selection: $viewModel.side) {
                        ForEach(EdgeSide.allCases) { side in
                            Text(side.label).tag(side)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }

                Divider()

                HStack {
                    Text("Align crosshair to")
                        .font(.system(size: 13))
                    Spacer()
                    Picker("Align crosshair to", selection: $viewModel.anchor) {
                        ForEach(RemoteAnchor.allCases) { anchor in
                            Text(anchor.label).tag(anchor)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
            )

            Text(helperExplanation)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
        }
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
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.24), lineWidth: 0.75)
        )
    }

    // MARK: - Saved Layouts Strip (Interactive Liquid Glass Capsules)

    private var savedLayoutsBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Saved Layouts")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Click to re-apply")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)

            glassContainer(spacing: 10) {
                HStack(spacing: 8) {
                    ForEach(EdgeSide.allCases) { side in
                        if let saved = viewModel.savedBySide[side] {
                            let isCurrent = viewModel.side == side
                            Button {
                                viewModel.applySaved(for: side)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: side == .left ? "rectangle.lefthalf.inset.filled" : "rectangle.righthalf.inset.filled")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Mac on \(side.label)")
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text("\(saved.anchor.label) edge · \(Int(round(saved.localFraction * 100)))%")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.tertiary)
                                        .opacity(hoveredPreset == side ? 1 : 0.45)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .modifier(InteractiveGlassCard(id: "preset-\(side.rawValue)", namespace: glassNS))
                            .onHover { hovering in
                                withAnimation(.easeInOut(duration: 0.15)) {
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

    // MARK: - Primary Action Dock (Morphing Liquid Glass Container)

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
                        }
                        Text(viewModel.isApplying ? "Applying…" : "Align with Crosshair")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .modifier(LiquidActionButton(prominent: !hasPendingScrub, id: "primaryAlign", namespace: actionNS))
                .controlSize(.large)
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
