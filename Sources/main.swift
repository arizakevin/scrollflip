// ScrollFlip — menu bar toggle for natural scrolling, with an optional
// "smart" mode that keeps natural scrolling on the trackpad and Magic Mouse
// while regular mouse wheels scroll the traditional way.
//
// Left-click the menu bar icon: toggle natural scrolling.
// Right-click (or Control/Option-click): open the menu.

import AppKit
import ApplicationServices
import ServiceManagement
import SwiftUI
import os

/// `.notice` so the lines are kept; read with `/usr/bin/log show --predicate 'subsystem == "com.chelonelabs.scrollflip"'`.
let logger = Logger(subsystem: "com.chelonelabs.scrollflip", category: "app")

// MARK: - System natural-scroll setting

/// Reads and writes the system-wide "Natural scrolling" setting.
/// Uses the same private function System Settings calls, so the change
/// applies immediately, and also writes the preference so it persists.
enum NaturalScroll {
    private typealias Setter = @convention(c) (Bool) -> Void
    private typealias Getter = @convention(c) () -> Bool

    private static let key = "com.apple.swipescrolldirection" as CFString
    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/PreferencePanesSupport.framework/PreferencePanesSupport",
        RTLD_LAZY)
    private static let setter: Setter? = handle
        .flatMap { dlsym($0, "setSwipeScrollDirection") }
        .map { unsafeBitCast($0, to: Setter.self) }
    private static let getter: Getter? = handle
        .flatMap { dlsym($0, "swipeScrollDirection") }
        .map { unsafeBitCast($0, to: Getter.self) }

    static let changedNotification = Notification.Name("SwipeScrollDirectionDidChangeNotification")

    static var isEnabled: Bool {
        if let getter { return getter() }
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        return (CFPreferencesCopyAppValue(key, kCFPreferencesAnyApplication) as? Bool) ?? true
    }

    static func set(_ enabled: Bool) {
        setter?(enabled)
        CFPreferencesSetValue(key, enabled as CFBoolean, kCFPreferencesAnyApplication,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        DistributedNotificationCenter.default().postNotificationName(
            changedNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }
}

// MARK: - Scroll event tap (smart mode)

/// State read from the event-tap callback. The tap runs on the main run loop,
/// so everything here is only touched from the main thread.
enum TapState {
    static var reverseMouseWheels = false
    static var naturalEnabled = true
    static var port: CFMachPort?
}

/// Trackpads and the Magic Mouse send *continuous* scroll events; ordinary
/// mouse wheels send discrete, line-based ones. When natural scrolling is on,
/// flip only the discrete events so wheels scroll the traditional way.
private let scrollCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let port = TapState.port { CGEvent.tapEnable(tap: port, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard type == .scrollWheel,
          TapState.reverseMouseWheels,
          TapState.naturalEnabled,
          event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0
    else { return Unmanaged.passUnretained(event) }

    let intFields: [CGEventField] = [
        .scrollWheelEventDeltaAxis1, .scrollWheelEventDeltaAxis2,
        .scrollWheelEventPointDeltaAxis1, .scrollWheelEventPointDeltaAxis2,
    ]
    let fixedFields: [CGEventField] = [
        .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis2,
    ]
    // Read everything first: setting one field can recompute the others.
    let ints = intFields.map { event.getIntegerValueField($0) }
    let fixeds = fixedFields.map { event.getDoubleValueField($0) }
    for (field, value) in zip(intFields, ints) { event.setIntegerValueField(field, value: -value) }
    for (field, value) in zip(fixedFields, fixeds) { event.setDoubleValueField(field, value: -value) }
    return Unmanaged.passUnretained(event)
}

enum ScrollTap {
    static var isRunning: Bool { TapState.port != nil }

    /// Returns false when the app lacks Accessibility permission.
    @discardableResult
    static func start() -> Bool {
        if isRunning { return true }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: scrollCallback, userInfo: nil)
        else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        TapState.port = port
        logger.notice("Scroll tap started: mouse wheels scroll the traditional way")
        return true
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private var retryTimer: Timer?
    private let welcomeModel = WelcomeModel()
    private var welcomeWindow: NSWindow?
    private var welcomeTimer: Timer?
    private var aboutWindow: NSWindow?
    private let smartKey = "reverseMouseWheels"
    private let welcomedKey = "welcomeShown"

    private var smartMode: Bool {
        get { UserDefaults.standard.object(forKey: smartKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: smartKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One copy at a time: two event taps would each flip mouse wheels and cancel out.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id)
               .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated }) {
            logger.notice("Another copy is running; quitting")
            NSApp.terminate(nil)
            return
        }
        logger.notice("Launched; natural scrolling \(NaturalScroll.isEnabled ? "on" : "off", privacy: .public), mouse-wheel reversal \(self.smartMode ? "on" : "off", privacy: .public)")

        installMainMenu()
        menu.delegate = self
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(refresh), name: NaturalScroll.changedNotification, object: nil)
        // Cheap safety net in case a change arrives without the notification.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }

        // The welcome window explains Accessibility before macOS asks; later the icon and menu show it is missing.
        applySmartMode(prompt: false)
        refresh()
        MainActor.assumeIsolated { Updater.shared.start() }
        if !UserDefaults.standard.bool(forKey: welcomedKey) { showWelcome() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWelcome()
        return false
    }

    // MARK: Clicks

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
            || event?.modifierFlags.contains(.option) == true
        if wantsMenu {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            toggleNatural()
        }
    }

    @objc private func toggleNatural() {
        let enabled = !NaturalScroll.isEnabled
        NaturalScroll.set(enabled)
        logger.notice("Natural scrolling turned \(enabled ? "on" : "off", privacy: .public)")
        refresh()
    }

    @objc private func toggleSmartMode() {
        smartMode.toggle()
        logger.notice("Mouse-wheel reversal turned \(self.smartMode ? "on" : "off", privacy: .public)")
        applySmartMode(prompt: true)
        refresh()
    }

    @objc private func toggleLaunchAtLogin() {
        setLaunchAtLogin(SMAppService.mainApp.status != .enabled)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func checkForUpdates() {
        MainActor.assumeIsolated { Updater.shared.checkForUpdates() }
    }

    @objc private func reportProblem() {
        if let url = URL(string: About.repository + "/issues/new") { NSWorkspace.shared.open(url) }
    }

    @objc private func showAbout() {
        if aboutWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: AboutView()))
            window.title = "About ScrollFlip"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            aboutWindow = window
        }
        bringForward(aboutWindow)
    }

    @objc private func openAccessibilitySettings() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Welcome window

    private func showWelcome() {
        if welcomeWindow == nil {
            welcomeModel.requestAccessibility = { [weak self] in self?.openAccessibilitySettings() }
            welcomeModel.setLaunchAtLogin = { [weak self] in
                self?.setLaunchAtLogin($0)
                self?.updateWelcome()
            }
            welcomeModel.done = { [weak self] in self?.welcomeWindow?.close() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(model: welcomeModel)))
            window.title = "Welcome to ScrollFlip"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            welcomeWindow = window
        }
        updateWelcome()
        welcomeTimer?.invalidate()
        welcomeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.updateWelcome() }
        bringForward(welcomeWindow)
    }

    /// The Dock icon shows while a window is open, so a window behind System Settings can be found again.
    private func bringForward(_ window: NSWindow?) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func updateWelcome() {
        let granted = AXIsProcessTrusted()
        // System Settings is in front at this point: come back to show the green tick and the Done button.
        if granted, !welcomeModel.accessibilityGranted, welcomeWindow?.isVisible == true { bringForward(welcomeWindow) }
        welcomeModel.accessibilityGranted = granted
        welcomeModel.launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === welcomeWindow {
            welcomeTimer?.invalidate()
            UserDefaults.standard.set(true, forKey: welcomedKey)
        }
        // The closing window still counts as visible here, so look once it is gone.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.welcomeWindow?.isVisible != true, self.aboutWindow?.isVisible != true else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    /// The menu bar while a window is open, and the usual keys: ⌘W, ⌘H and ⌘Q.
    private func installMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About ScrollFlip", action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide ScrollFlip", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit ScrollFlip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let mainMenu = NSMenu()
        for submenu in [appMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        NSApp.mainMenu = mainMenu
    }

    // MARK: Smart mode

    private func applySmartMode(prompt: Bool) {
        TapState.reverseMouseWheels = smartMode
        guard smartMode, !ScrollTap.isRunning else { return }
        if ScrollTap.start() { return }
        if prompt {
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        logger.notice("Waiting for Accessibility access to reverse mouse wheels")
        // Keep trying until the user grants Accessibility access.
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            if ScrollTap.start() {
                logger.notice("Accessibility access granted")
                timer.invalidate()
                self?.refresh()
            }
        }
    }

    // MARK: UI

    @objc private func refresh() {
        let natural = NaturalScroll.isEnabled
        TapState.naturalEnabled = natural

        let needsPermission = smartMode && !ScrollTap.isRunning
        let symbol = natural ? "arrow.up.and.down.circle.fill" : "arrow.up.and.down.circle"
        let image = NSImage(systemSymbolName: needsPermission ? "exclamationmark.circle" : symbol,
                            accessibilityDescription: "Natural scrolling")
        image?.isTemplate = true
        statusItem.button?.image = image

        var tip = "Natural scrolling: \(natural ? "On" : "Off")"
        if smartMode && natural { tip += " (mouse wheels: traditional)" }
        if needsPermission { tip += "\nNeeds Accessibility access for mouse wheels" }
        statusItem.button?.toolTip = tip + "\nClick to toggle · Right-click for menu"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()

        let natural = NSMenuItem(title: "Natural Scrolling", action: #selector(toggleNatural), keyEquivalent: "")
        natural.state = NaturalScroll.isEnabled ? .on : .off
        natural.target = self
        menu.addItem(natural)

        let smart = NSMenuItem(title: "Traditional Scrolling for Mouse Wheels",
                               action: #selector(toggleSmartMode), keyEquivalent: "")
        smart.state = smartMode ? .on : .off
        smart.target = self
        smart.toolTip = "Trackpad and Magic Mouse keep natural scrolling; other mice scroll the traditional way."
        menu.addItem(smart)

        if smartMode && !ScrollTap.isRunning {
            let grant = NSMenuItem(title: "Grant Accessibility Access…",
                                   action: #selector(openAccessibilitySettings), keyEquivalent: "")
            grant.target = self
            menu.addItem(grant)
        }

        menu.addItem(.separator())

        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        login.target = self
        menu.addItem(login)

        let hint = NSMenuItem(title: "Click the icon to toggle natural scrolling", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)

        menu.addItem(.separator())
        var items = [("About ScrollFlip", #selector(showAbout)), ("Report a Problem", #selector(reportProblem))]
        if MainActor.assumeIsolated({ Updater.shared.isAvailable }) { items.insert(("Check for Updates…", #selector(checkForUpdates)), at: 1) }
        for (title, action) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit ScrollFlip", action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
