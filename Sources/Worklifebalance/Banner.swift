import SwiftUI

private let bannerSize = NSSize(width: 344, height: 72)
private let screenMargin: CGFloat = 12
/*
 The banner stays until the pointer rests on it for a few seconds
 or its close button is clicked
 */
private let hoverDuration: TimeInterval = 3

private class BannerModel: ObservableObject {
    @Published var title = ""
    @Published var body = ""
    @Published var startNext: (() -> Void)?
    /// The close button appears while the pointer is over the banner, like system notifications
    @Published var hovered = false
}

private class BannerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
}

/// Tracks hover even while the app is in the background
private class HoverTrackingView: NSView {
    var onHover: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with _: NSEvent) { onHover?(true) }
    override func mouseExited(with _: NSEvent) { onHover?(false) }
}

/// Primary pill button that stays readable even though the banner never becomes the active window
private struct PillButton: View {
    let title: String
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.alertRed.opacity(hover.isHovered ? 0.88 : 1)))
                .contentShape(Capsule())
        }
        .buttonStyle(PillPressStyle())
        .onHover { hover.isHovered = $0 }
        .animation(.easeOut(duration: Theme.Duration.hover), value: hover.isHovered)
    }
}

private struct PillPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

private struct BannerView: View {
    @ObservedObject var model: BannerModel
    @ObservedObject private var l10n = L10n.shared
    let dismiss: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(model.body)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let startNext = model.startNext {
                    PillButton(title: l10n.t("notify.startNext")) {
                        startNext()
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(Color.black.opacity(0.7))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.white.opacity(0.95)))
                    .overlay(Circle().stroke(Color.black.opacity(0.14), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 0.5)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle(pressedOpacity: 0.6))
            .help(l10n.t("notify.dismiss"))
            .accessibilityLabel(l10n.t("notify.dismiss"))
            .padding(4)
            .opacity(model.hovered ? 1 : 0)
            .allowsHitTesting(model.hovered)
            .animation(.easeOut(duration: 0.15), value: model.hovered)
        }
        .frame(width: bannerSize.width, height: bannerSize.height)
    }
}

/// A stretchable rounded-rectangle mask for NSVisualEffectView
private func roundedMask(radius: CGFloat) -> NSImage {
    let edge = radius * 2 + 1
    let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        return true
    }
    image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
    image.resizingMode = .stretch
    return image
}

/// A small floating reminder styled after macOS notification banners
class TBBanner {
    static let shared = TBBanner()

    private let model = BannerModel()
    private var panel: BannerPanel?
    private var hideWorkItem: DispatchWorkItem?
    /// Bumped on every show/hide so a finished hide animation can't close a newer banner
    private var generation = 0
    private var isHiding = false

    func show(title: String, body: String, startNext: (() -> Void)?) {
        model.title = title
        model.body = body
        model.startNext = startNext
        model.hovered = false

        let panel = self.panel ?? makePanel()
        self.panel = panel
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let target = NSRect(x: visible.maxX - bannerSize.width - screenMargin,
                            y: visible.maxY - bannerSize.height - screenMargin,
                            width: bannerSize.width, height: bannerSize.height)

        generation += 1
        isHiding = false
        if !panel.isVisible {
            // Slide in from beyond the right edge of the screen
            panel.setFrame(target.offsetBy(dx: bannerSize.width + screenMargin * 2, dy: 0),
                           display: false)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
        panel.invalidateShadow()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            // Slight overshoot, like the system's spring-in banners
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.1, 0.35, 1)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
        hideWorkItem?.cancel()
    }

    func hide() {
        hideWorkItem?.cancel()
        guard let panel = panel, panel.isVisible, !isHiding else { return }
        generation += 1
        isHiding = true
        let hiding = generation
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(panel.frame.offsetBy(dx: bannerSize.width / 2, dy: 0),
                                      display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self = self, self.generation == hiding else { return }
            self.isHiding = false
            panel.orderOut(nil)
        })
    }

    private func scheduleHide(after delay: TimeInterval) {
        hideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.hide()
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func makePanel() -> BannerPanel {
        let panel = BannerPanel(contentRect: NSRect(origin: .zero, size: bannerSize),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isRestorable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let frame = NSRect(origin: .zero, size: bannerSize)
        let hover = HoverTrackingView(frame: frame)
        hover.autoresizingMask = [.width, .height]
        hover.onHover = { [weak self] over in
            guard let self = self else { return }
            self.model.hovered = over
            if over {
                self.scheduleHide(after: hoverDuration)
            } else {
                self.hideWorkItem?.cancel()
            }
        }

        let host = ClickThroughHostingView(rootView: BannerView(model: model) { [weak self] in
            self?.hide()
        })
        host.frame = frame
        host.autoresizingMask = [.width, .height]
        hover.addSubview(host)

        // Frosted like system notifications; clear glass would hurt legibility here
        let effect = NSVisualEffectView(frame: frame)
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        // A mask (rather than a layer corner radius) also shapes the window shadow,
        // so the shadow follows the rounded corners instead of a square outline
        let radius: CGFloat
        if #available(macOS 26, *) {
            radius = 22
        } else {
            radius = 16
        }
        effect.maskImage = roundedMask(radius: radius)
        effect.addSubview(hover)
        panel.contentView = effect
        panel.invalidateShadow()
        return panel
    }
}
