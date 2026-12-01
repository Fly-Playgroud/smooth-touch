// 本文件已被 Smooth Touch 修改。
import SwiftUI
import AppKit

@main
struct SmoothTouchApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel()
                .environmentObject(state)
        } label: {
            Image(systemName: state.enabled ? "cursorarrow.motionlines" : "cursorarrow")
        }
        .menuBarExtraStyle(.window)

        Window("Smooth Touch Settings", id: "settings") {
            SettingsView()
                .environmentObject(state)
                .frame(minWidth: 720, minHeight: 520)
        }
        .defaultSize(width: 780, height: 580)
    }
}
