import AppKit
import SwiftUI

@main
struct RawCullXMPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = CatalogModel()

    var body: some Scene {
        WindowGroup("RawCullXMP") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1000, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Catalog…") { model.chooseFolder() }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .newItem) {
                Divider()
                Button("Export Ratings to XMP…") { model.activeSheet = .export }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.folder == nil)
                Button("Import Ratings from XMP…") { model.activeSheet = .import }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.folder == nil)
                Button("Copy Tagged Files…") { model.activeSheet = .copy }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.folder == nil)
            }
        }
    }
}

/// Run from `swift run` the process has no app bundle; make it a regular,
/// frontmost app so the window gets keyboard focus.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        true
    }
}
