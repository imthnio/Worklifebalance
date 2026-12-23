import AppKit
import os
import SwiftUI

let appLog = Logger(subsystem: "com.imthnio.Worklifebalance", category: "app")

private let digitFont = NSFont.monospacedDigitSystemFont(ofSize: 0, weight: .regular)
private let titleAttributes: [NSAttributedString.Key: Any] = {
    let paragraphStyle = NSMutableParagraphStyle()
    paragraphStyle.lineHeightMultiple = 0.9
    paragraphStyle.alignment = .center
    return [
        .font: digitFont,
        .paragraphStyle: paragraphStyle,
    ]
}()

/// Menu bar only app: an AppKit entry point keeps the launch free of stray SwiftUI windows.
@main
enum WorklifebalanceApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = TBStatusItem()
        TBStatusItem.shared = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.mainMenu = TBStatusItem.makeMainMenu()
        app.run()
    }
}

extension Notification.Name {
    static let tbPopoverWillShow = Notification.Name("tbPopoverWillShow")
    static let tbPopoverDidClose = Notification.Name("tbPopoverDidClose")
}

class TBStatusItem: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var popover = NSPopover()
    private var statusBarItem: NSStatusItem?
    private var timer: TBTimer!
    private var termSignal: DispatchSourceSignal?
    private var localKeyMonitor: Any?
    /// When the transient popover closed itself (e.g. a click on the status item)
    private var popoverClosedAt: Date?
    static var shared: TBStatusItem!

    func applicationDidFinishLaunching(_: Notification) {
        TBStatusItem.shared = self
        // The installer quits the running copy with SIGTERM; exit normally so focus time is saved
        signal(SIGTERM, SIG_IGN)
        termSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termSignal?.setEventHandler { NSApp.terminate(nil) }
        termSignal?.resume()

        statusBarItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength
        )
        statusBarItem?.button?.imagePosition = .imageLeft
        setIcon(working: false)
        statusBarItem?.button?.action = #selector(TBStatusItem.statusItemClicked(_:))
        statusBarItem?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusBarItem?.button?.target = self

        timer = TBTimer()
        let controller = NSHostingController(rootView: TBPopoverView(timer: timer))
        controller.sizingOptions = [.preferredContentSize]
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = controller

        // In-app shortcuts (e.g. ⌘Q) for the panel and the reminder banner
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            HotKeyCenter.shared.handleLocalKeyDown(event) ? nil : event
        }
    }

    func setTitle(title: String?) {
        let string = title.map { $0.isEmpty ? "" : " \($0)" } ?? ""
        statusBarItem?.button?.attributedTitle = NSAttributedString(
            string: string,
            attributes: titleAttributes
        )
    }

    func setIcon(working: Bool) {
        statusBarItem?.button?.image = working ? workIcon : idleIcon
    }

    private let idleIcon = catHeadImage(filled: false)
    private let workIcon = catHeadImage(filled: true)

    func applicationWillTerminate(_: Notification) {
        // Keep the focus time of a round that is still running
        TBStats.shared.end()
    }

    func popoverDidClose(_: Notification) {
        popoverClosedAt = Date()
        NotificationCenter.default.post(name: .tbPopoverDidClose, object: nil)
    }

    func showPopover(_: AnyObject?) {
        if let button = statusBarItem?.button {
            // Rebuild so the menu bar follows the language chosen in the settings
            NSApp.mainMenu = TBStatusItem.makeMainMenu()
            NotificationCenter.default.post(name: .tbPopoverWillShow, object: nil)
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: NSRectEdge.minY)
            popover.contentViewController?.view.window?.makeKey()
            // Don't start editing the duration field right away
            popover.contentViewController?.view.window?.makeFirstResponder(nil)
        }
    }

    func closePopover(_ sender: AnyObject?) {
        popover.performClose(sender)
    }

    /// Keeps the popover open while a modal panel (such as NSOpenPanel) is presented
    func withPopoverPinned<T>(_ body: () -> T) -> T {
        let previousBehavior = popover.behavior
        popover.behavior = .applicationDefined
        defer {
            popover.behavior = previousBehavior
            if popover.isShown {
                popover.contentViewController?.view.window?.makeKey()
            }
        }
        return body()
    }

    enum ClickAction {
        case togglePanel, startStop, none
    }

    /// Time of the previous left click on the menu bar icon
    private var lastLeftClick: TimeInterval?

    /*
     Right click (or Control-click) opens the panel, a left double click starts or stops the timer.
     On recent macOS the menu bar relays every click as a separate single click
     (clickCount is always 1), so double clicks are detected by timing.
     */
    func clickAction(isRightClick: Bool, clickCount: Int,
                     at now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> ClickAction {
        if isRightClick {
            lastLeftClick = nil
            return .togglePanel
        }
        if clickCount == 2 {
            lastLeftClick = nil
            return .startStop
        }
        if clickCount > 2 {
            lastLeftClick = nil
            return .none
        }
        if let last = lastLeftClick, now - last <= NSEvent.doubleClickInterval {
            lastLeftClick = nil
            return .startStop
        }
        lastLeftClick = now
        return .none
    }

    @objc func statusItemClicked(_ sender: AnyObject?) {
        guard let event = NSApp.currentEvent else { return }
        let isRightClick = event.type == .rightMouseUp ||
            (event.type == .leftMouseUp && event.modifierFlags.contains(.control))
        switch clickAction(isRightClick: isRightClick, clickCount: event.clickCount) {
        case .togglePanel:
            togglePopover(sender)
        case .startStop:
            closePopover(sender)
            timer.startStop()
        case .none:
            break
        }
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover(sender)
        } else if let closedAt = popoverClosedAt, Date().timeIntervalSince(closedAt) < 0.25 {
            // The click that got us here already dismissed the transient popover; don't reopen it
            popoverClosedAt = nil
        } else {
            popoverClosedAt = nil
            showPopover(sender)
        }
    }

    /// Minimal main menu so text editing shortcuts and the app menu work while the panel is key.
    static func makeMainMenu() -> NSMenu {
        let l10n = L10n.shared
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: l10n.t("menu.hide"),
                        action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: l10n.t("quit"),
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: l10n.t("menu.edit"))
        editMenu.addItem(withTitle: l10n.t("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: l10n.t("menu.redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: l10n.t("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: l10n.t("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: l10n.t("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: l10n.t("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        return mainMenu
    }
}
