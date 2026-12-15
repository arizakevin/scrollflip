// The small window shown on the first launch, and again when ScrollFlip is
// opened from Finder while it is already running.

import AppKit
import SwiftUI

/// What the window shows, kept current while it is open.
final class WelcomeModel: ObservableObject {
    @Published var accessibilityGranted = false
    @Published var launchAtLogin = false

    var requestAccessibility: () -> Void = {}
    var setLaunchAtLogin: (Bool) -> Void = { _ in }
    var done: () -> Void = {}
}

struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    var icon: NSImage = NSApp.applicationIconImage

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 80, height: 80)
                    .accessibilityHidden(true)
                Text("ScrollFlip")
                    .font(.title.weight(.semibold))
                Text("Natural scrolling for the trackpad, traditional for the mouse.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 20) {
                row("arrow.up.and.down.circle.fill", "Find it in the menu bar",
                    "Click this icon to turn natural scrolling on or off. Right-click it for options.")

                row("computermouse", "Allow Accessibility access",
                    "ScrollFlip needs it to change how the mouse wheel scrolls. The menu bar switch works without it.") {
                    if model.accessibilityGranted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Allow…") { model.requestAccessibility() }
                    }
                }

                row("power", "Launch at login", "Start ScrollFlip when you log in.") {
                    Toggle("Launch at login", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            Button("Done") { model.done() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
        .padding(28)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        row(symbol, title, detail) { EmptyView() }
    }

    private func row<Accessory: View>(_ symbol: String, _ title: String, _ detail: String,
                                      @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
        }
    }
}
