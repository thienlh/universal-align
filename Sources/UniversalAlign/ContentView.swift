import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 14) {
            liveAlignmentStage

            if !viewModel.isAccessibilityTrusted {
                accessibilityCard
            }

            controlsSection

            if !viewModel.savedBySide.isEmpty {
                savedPresetsSection
            }

            actionBar

            statusPill
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(width: 384)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    viewModel.undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .help("Undo last alignment")
                .disabled(!viewModel.canUndo)
            }

            ToolbarItem(placement: .primaryAction) {
                let pct = Int(round((viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction) * 100))
                HStack(spacing: 5) {
                    Circle()
                        .fill(viewModel.isAccessibilityTrusted ? Color.cyan : Color.orange)
                        .frame(width: 6, height: 6)
                    Text("\(pct)%")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                }
                .padding(.horizontal, 6)
                .help(viewModel.isAccessibilityTrusted ? "Accessibility enabled" : "Accessibility permission needed")
            }
        }
        .navigationSubtitle(viewModel.lastConnectedPair ?? "Universal Control")
        .onAppear {
            viewModel.refreshTrust(prompt: false)
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: viewModel.side)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: viewModel.anchor)
        .animation(.easeInOut(duration: 0.22), value: viewModel.statusMessage)
        .animation(.easeInOut(duration: 0.22), value: viewModel.errorMessage)
        .animation(.easeInOut(duration: 0.22), value: viewModel.isAccessibilityTrusted)
    }

    // MARK: - Interactive Live Alignment Stage

    private var liveAlignmentStage: some View {
        let fraction = viewModel.savedBySide[viewModel.side]?.localFraction ?? viewModel.lastFraction

        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            let imacW: CGFloat = 132
            let imacH: CGFloat = 90
            let mbpW: CGFloat = 94
            let mbpH: CGFloat = 58
            let gap: CGFloat = 18

            let totalW = imacW + gap + mbpW
            let startX = (w - totalW) / 2
            let imacX = viewModel.side == .right ? startX : (startX + mbpW + gap)
            let mbpX = viewModel.side == .right ? (imacX + imacW + gap) : startX

            let imacTop: CGFloat = 18
            let alignY = imacTop + fraction * imacH
            let rawMbpTop = alignY - viewModel.anchor.normalizedOffset * mbpH
            let mbpTop = min(max(rawMbpTop, 12), h - mbpH - 36)

            let seamX = viewModel.side == .right ? (imacX + imacW + gap / 2) : (mbpX + mbpW + gap / 2)
            let laserMinX = viewModel.side == .right ? (imacX + 18) : (mbpX + 8)
            let laserMaxX = viewModel.side == .right ? (mbpX + mbpW - 8) : (imacX + imacW - 18)

            ZStack(alignment: .topLeading) {
                RadialGradient(
                    colors: [Color.cyan.opacity(0.18), Color.clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 180
                )
                .allowsHitTesting(false)

                StageDotGrid()
                    .opacity(0.6)
                    .allowsHitTesting(false)

                Circle()
                    .fill(Color.cyan.opacity(0.28))
                    .frame(width: 96, height: 96)
                    .blur(radius: 26)
                    .position(x: seamX, y: alignY)
                    .allowsHitTesting(false)

                // Click left or right half of the stage to switch linked Mac side
                HStack(spacing: 0) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.side = .left }
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.side = .right }
                }

                MiniIMacView(edgeOnRight: viewModel.side == .right)
                    .frame(width: imacW, height: imacH + 14)
                    .position(x: imacX + imacW / 2, y: imacTop + (imacH + 14) / 2)
                    .allowsHitTesting(false)

                MiniMacBookView()
                    .frame(width: mbpW + 10, height: mbpH + 9)
                    .position(x: mbpX + mbpW / 2, y: mbpTop + (mbpH + 9) / 2)
                    .allowsHitTesting(false)

                // Luminous horizontal alignment laser
                Path { path in
                    path.move(to: CGPoint(x: laserMinX, y: alignY))
                    path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                }
                .stroke(Color.cyan.opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .blur(radius: 4)
                .allowsHitTesting(false)

                Path { path in
                    path.move(to: CGPoint(x: laserMinX, y: alignY))
                    path.addLine(to: CGPoint(x: laserMaxX, y: alignY))
                }
                .stroke(Color.white, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .allowsHitTesting(false)

                // Precision crosshair reticle at seam
                ZStack {
                    Circle()
                        .fill(Color(red: 0.04, green: 0.08, blue: 0.15).opacity(0.88))
                        .frame(width: 19, height: 19)
                    Circle()
                        .stroke(Color.cyan, lineWidth: 1.8)
                        .frame(width: 19, height: 19)
                        .shadow(color: .cyan.opacity(0.95), radius: 6)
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
                .position(x: seamX, y: alignY)
                .allowsHitTesting(false)

                // Clean bottom caption pill
                HStack(spacing: 5) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text("Click side to flip · \(viewModel.anchor.label) edge at \(Int(round(fraction * 100)))%")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 10)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 10)
                .allowsHitTesting(false)
            }
        }
        .frame(height: 164)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.10, green: 0.15, blue: 0.25),
                            Color(red: 0.05, green: 0.08, blue: 0.14)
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
    }

    // MARK: - Accessibility Banner

    private var accessibilityCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.app.fill")
                .font(.system(size: 18))
                .foregroundStyle(.orange)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility Required")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("Needed once to move the tile in Displays → Arrange.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button("Grant") {
                viewModel.requestAccessibility()
            }
            .modifier(GlassButtonModifier(prominent: true, tint: .orange))
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .modifier(GlassSurface(cornerRadius: 14, interactive: false, tint: .orange.opacity(0.15)))
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Linked Mac", systemImage: "laptopcomputer")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $viewModel.side) {
                    ForEach(EdgeSide.allCases) { side in
                        Text(side.label).tag(side)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 146)
            }

            Divider()
                .opacity(0.35)

            HStack {
                Label("Match Edge", systemImage: "scope")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $viewModel.anchor) {
                    ForEach(RemoteAnchor.allCases) { anchor in
                        Text(anchor.label).tag(anchor)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 190)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .modifier(GlassSurface(cornerRadius: 14, interactive: false))
    }

    // MARK: - Saved Layouts

    private var savedPresetsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SAVED LAYOUTS")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            glassContainer {
                HStack(spacing: 10) {
                    ForEach(EdgeSide.allCases) { side in
                        if let saved = viewModel.savedBySide[side] {
                            Button {
                                viewModel.applySaved(for: side)
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: side == .left ? "rectangle.lefthalf.inset.filled" : "rectangle.righthalf.inset.filled")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.cyan)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(side.label)
                                            .font(.system(size: 12, weight: .semibold))
                                        Text("\(saved.anchor.label) · \(Int(round(saved.localFraction * 100)))%")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .modifier(GlassSurface(cornerRadius: 14, interactive: true))
                            .disabled(viewModel.isApplying)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Primary Action Bar

    private var actionBar: some View {
        glassContainer {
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
                    Text(viewModel.isApplying ? "Applying…" : "Align Displays")
                        .font(.system(size: 13.5, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .modifier(GlassButtonModifier(prominent: true, tint: .cyan))
            .controlSize(.large)
            .disabled(viewModel.isApplying)
            .keyboardShortcut(.return, modifiers: [])
        }
    }

    // MARK: - Status Feedback

    @ViewBuilder
    private var statusPill: some View {
        if let error = viewModel.errorMessage {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .modifier(GlassSurface(cornerRadius: 12, interactive: false, tint: .red.opacity(0.14)))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if !viewModel.statusMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: viewModel.isApplying ? "sparkles" : "checkmark.circle.fill")
                    .foregroundStyle(viewModel.isApplying ? Color.cyan : Color.green)
                Text(viewModel.statusMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .modifier(GlassSurface(cornerRadius: 12, interactive: false))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private func glassContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 12) {
                content()
            }
        } else {
            content()
        }
    }
}

// MARK: - Native Liquid Glass Modifiers (macOS 26+ with fallback)

private struct GlassSurface: ViewModifier {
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
            if cornerRadius >= 500 {
                content.glassEffect(base, in: .capsule)
            } else {
                content.glassEffect(base, in: .rect(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.15), lineWidth: 0.75))
        }
    }
}

private struct GlassButtonModifier: ViewModifier {
    var prominent: Bool
    var tint: Color?

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                if let tint {
                    content.buttonStyle(.glassProminent).tint(tint)
                } else {
                    content.buttonStyle(.glassProminent)
                }
            } else {
                content.buttonStyle(.glass)
            }
        } else {
            if prominent {
                if let tint {
                    content.buttonStyle(.borderedProminent).tint(tint)
                } else {
                    content.buttonStyle(.borderedProminent)
                }
            } else {
                content.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Miniature Stage Visuals

private struct StageDotGrid: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 16
            var x: CGFloat = 12
            while x < size.width - 8 {
                var y: CGFloat = 12
                while y < size.height - 8 {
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
                        .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                )
                .padding(.horizontal, 5)
                .shadow(color: .black.opacity(0.35), radius: 7, y: 4)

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
