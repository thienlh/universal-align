import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            if !viewModel.isAccessibilityTrusted {
                accessibilityBanner
            }

            controlsCard

            if !viewModel.savedBySide.isEmpty {
                savedPresetsCard
            }

            actionRow

            if let error = viewModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !viewModel.statusMessage.isEmpty {
                Label(viewModel.statusMessage, systemImage: viewModel.isApplying ? "hourglass" : "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(viewModel.isApplying ? Color.secondary : Color.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            viewModel.refreshTrust(prompt: false)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Universal Align")
                    .font(.headline)
                Text(viewModel.lastConnectedPair ?? "Universal Control edge alignment")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var accessibilityBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility Permission Needed", systemImage: "lock.shield")
                .font(.subheadline.weight(.semibold))
            Text("Enable Universal Align in Privacy & Security → Accessibility so it can drag the linked Mac tile in System Settings → Displays → Arrange.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Grant Accessibility Access…") {
                viewModel.requestAccessibility()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Linked Mac is on")
                    .font(.subheadline)
                Spacer()
                Picker("", selection: $viewModel.side) {
                    ForEach(EdgeSide.allCases) { side in
                        Text(side.label).tag(side)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 150)
            }

            HStack {
                Text("Line up crosshair with")
                    .font(.subheadline)
                Spacer()
                Picker("", selection: $viewModel.anchor) {
                    ForEach(RemoteAnchor.allCases) { anchor in
                        Text(anchor.label).tag(anchor)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 185)
            }

            Text("Click Align, point the guide at the \(viewModel.anchor.label.lowercased()) edge of your other Mac, and click to apply.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var savedPresetsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved Layouts")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(EdgeSide.allCases) { side in
                    if let saved = viewModel.savedBySide[side] {
                        Button {
                            viewModel.applySaved(for: side)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Mac on \(side.label)")
                                    .font(.caption.weight(.semibold))
                                Text("\(saved.anchor.label) · \(String(format: "%.0f%%", saved.localFraction * 100))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .disabled(viewModel.isApplying)
                    }
                }
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.startAlignment()
            } label: {
                HStack {
                    if viewModel.isApplying {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "scope")
                    }
                    Text(viewModel.isApplying ? "Applying…" : "Align")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.isApplying)
            .keyboardShortcut(.return, modifiers: [])

            Button("Undo") {
                viewModel.undo()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(!viewModel.canUndo)
        }
    }
}
