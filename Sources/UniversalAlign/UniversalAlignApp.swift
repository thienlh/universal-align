import AppKit
import SwiftUI

@main
struct UniversalAlignApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        Window("Universal Align", id: "main") {
            if #available(macOS 15.0, *) {
                ContentView(viewModel: viewModel)
                    .containerBackground(.ultraThinMaterial, for: .window)
            } else {
                ContentView(viewModel: viewModel)
                    .background(.ultraThinMaterial)
            }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        MenuBarExtra("Universal Align", systemImage: "plus.viewfinder") {
            Button("Align Displays…") {
                viewModel.startAlignment()
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])

            if !viewModel.savedBySide.isEmpty {
                Divider()
                ForEach(EdgeSide.allCases) { side in
                    if let saved = viewModel.savedBySide[side] {
                        Button("Apply \(side.label) (\(saved.anchor.label) · \(Int(round(saved.localFraction * 100)))%)") {
                            viewModel.applySaved(for: side)
                        }
                    }
                }
            }

            if viewModel.canUndo {
                Divider()
                Button("Undo Last Alignment") {
                    viewModel.undo()
                }
            }

            Divider()
            Button("Show Window") {
                NSApp.activate(ignoringOtherApps: true)
                if let win = NSApp.windows.first(where: { $0.title == "Universal Align" }) {
                    win.makeKeyAndOrderFront(nil)
                }
            }
            Button("Quit Universal Align") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: [.command])
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            for window in NSApp.windows where window.title == "Universal Align" {
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = true
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
