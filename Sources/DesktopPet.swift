import AppKit
import Combine
import QuartzCore

// Fractions describe the available travel range of the whole pet, including on smaller displays.
struct PetPlacement {
    let horizontal: CGFloat
    let vertical: CGFloat

    init(origin: CGPoint, screen: CGRect, size: CGSize) {
        horizontal = min(1, max(0, (origin.x - screen.minX) / max(1, screen.width - size.width)))
        vertical = min(1, max(0, (origin.y - screen.minY) / max(1, screen.height - size.height)))
    }

    init(horizontal: CGFloat, vertical: CGFloat) {
        self.horizontal = min(1, max(0, horizontal))
        self.vertical = min(1, max(0, vertical))
    }

    func origin(screen: CGRect, size: CGSize) -> CGPoint {
        CGPoint(x: round(screen.minX + horizontal * max(0, screen.width - size.width)),
                y: round(screen.minY + vertical * max(0, screen.height - size.height)))
    }
}

struct PetArt {
    let image: CGImage
    let footCenter: CGFloat
    var aspect: CGFloat { CGFloat(image.width) / CGFloat(image.height) }
    private let alpha: [UInt8]
    private let width: Int
    private let height: Int
    private let trim: CGRect

    init?(_ url: URL) {
        guard let original = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        // A small alpha map also keeps wide transparent margins out of the panel's hit region.
        let ratio = min(1, 256 / Double(max(original.width, original.height)))
        let w = max(1, Int(ceil(Double(original.width) * ratio)))
        let h = max(1, Int(ceil(Double(original.height) * ratio)))
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            ctx.draw(original, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var mask = [UInt8](repeating: 0, count: w * h)
        var left = w, top = h, right = -1, bottom = -1
        for index in mask.indices {
            let value = pixels[index * 4 + 3]
            mask[index] = value
            if value > 10 {
                let x = index % w, y = index / w
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return nil }
        left = max(0, left - 1); top = max(0, top - 1)
        right = min(w - 1, right + 1); bottom = min(h - 1, bottom + 1)
        let mapRect = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        let sourceRect = mapRect.applying(CGAffineTransform(scaleX: CGFloat(original.width) / CGFloat(w),
                                                            y: CGFloat(original.height) / CGFloat(h))).integral
        guard let cropped = original.cropping(to: sourceRect) else { return nil }
        // Use the shoes, rather than a moving arm or cup, to align the two silhouettes.
        var mass = 0, moment = 0
        let firstFootRow = max(top, bottom - max(2, Int(mapRect.height * 0.1)))
        for y in firstFootRow...bottom {
            for x in left...right {
                let weight = Int(mask[y * w + x])
                mass += weight
                moment += (x - left) * weight
            }
        }
        footCenter = mass > 0 ? (CGFloat(moment) / CGFloat(mass) + 0.5) / mapRect.width : 0.5
        image = cropped
        alpha = mask
        width = w
        height = h
        trim = mapRect
    }

    func contains(_ point: CGPoint, in bounds: CGRect) -> Bool {
        guard bounds.contains(point), bounds.width > 0, bounds.height > 0 else { return false }
        let px = (point.x - bounds.minX) / bounds.width
        let py = (bounds.maxY - point.y) / bounds.height
        let x = min(width - 1, Int(trim.minX + px * trim.width))
        let y = min(height - 1, Int(trim.minY + py * trim.height))
        return alpha[y * width + x] > 10
    }
}

struct PetPoseLayout {
    let rest: CGRect
    let sip: CGRect?
    let size: CGSize

    init(rest art: PetArt, sip alternate: PetArt?) {
        let left = max(art.aspect * art.footCenter, (alternate?.aspect ?? 0) * (alternate?.footCenter ?? 0))
        let right = max(art.aspect * (1 - art.footCenter), (alternate?.aspect ?? 0) * (1 - (alternate?.footCenter ?? 0)))
        let height = min(176, 160 / (left + right))
        func rect(_ pose: PetArt) -> CGRect {
            CGRect(x: 3 + height * (left - pose.aspect * pose.footCenter), y: 4, width: height * pose.aspect, height: height)
        }
        rest = rect(art)
        sip = alternate.map(rect)
        size = CGSize(width: ceil((left + right) * height) + 6, height: ceil(height) + 8)
    }
}

private final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class PetCanvas: NSView {
    private let art: PetArt
    private let sipArt: PetArt?
    private let figure = CALayer()
    private let resting = CALayer()
    private let sipping = CALayer()
    private let openCalendar: () -> Void
    private let hidePet: () -> Void
    private let recordPosition: () -> Void
    private var pressLocation: CGPoint?
    private var pressOrigin = CGPoint.zero
    private var dragged = false
    private var shown = false

    init(art: PetArt, sip: PetArt?, openCalendar: @escaping () -> Void, hidePet: @escaping () -> Void,
         recordPosition: @escaping () -> Void) {
        self.art = art
        self.sipArt = sip
        self.openCalendar = openCalendar
        self.hidePet = hidePet
        self.recordPosition = recordPosition
        let layout = PetPoseLayout(rest: art, sip: sip)
        super.init(frame: CGRect(origin: .zero, size: layout.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        figure.frame = bounds
        layer?.addSublayer(figure)
        resting.contents = art.image
        resting.frame = layout.rest
        figure.addSublayer(resting)
        if let sip, let frame = layout.sip {
            sipping.contents = sip.image
            sipping.frame = frame
            sipping.opacity = 0
            figure.addSublayer(sipping)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("银桑桌宠")
        setAccessibilityHelp("点击打开周日历，拖动调整位置，右键可隐藏。")
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateMotion),
                name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { openCalendar(); return true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let origin = (figure.presentation()?.frame ?? figure.frame).origin
        let onFigure = CGPoint(x: local.x - origin.x, y: local.y - origin.y)
        let restVisible = (resting.presentation()?.opacity ?? resting.opacity) > 0.05
        let sipVisible = (sipping.presentation()?.opacity ?? sipping.opacity) > 0.05
        if restVisible && art.contains(onFigure, in: resting.frame) { return self }
        if sipVisible && sipArt?.contains(onFigure, in: sipping.frame) == true { return self }
        return nil
    }

    func setShown(_ value: Bool) {
        shown = value
        updateMotion()
    }

    @objc private func updateMotion() {
        figure.removeAnimation(forKey: "idle")
        resting.removeAnimation(forKey: "pose")
        sipping.removeAnimation(forKey: "pose")
        guard shown, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, pressLocation == nil else { return }
        let bob = CABasicAnimation(keyPath: "transform.translation.y")
        bob.fromValue = -1.4; bob.toValue = 1.4
        bob.duration = 1.65; bob.autoreverses = true; bob.repeatCount = .infinity
        bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        figure.add(bob, forKey: "idle")
        guard sipArt != nil else { return }
        // Keep the entire 21-second sequence on the compositor, without waking the app to poll.
        let transition = CAKeyframeAnimation(keyPath: "opacity")
        transition.duration = 21
        transition.repeatCount = .infinity
        transition.beginTime = CACurrentMediaTime()
        transition.keyTimes = [0, 0.82, 0.827, 0.922, 0.929, 1]
        transition.values = [0, 0, 1, 1, 0, 0]
        sipping.add(transition, forKey: "pose")
        transition.values = [1, 1, 0, 0, 1, 1]
        resting.add(transition, forKey: "pose")
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        pressLocation = window.convertPoint(toScreen: event.locationInWindow)
        pressOrigin = window.frame.origin
        dragged = false
        updateMotion()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let start = pressLocation else { return }
        let location = window.convertPoint(toScreen: event.locationInWindow)
        let dx = location.x - start.x, dy = location.y - start.y
        guard dragged || hypot(dx, dy) >= 4 else { return }
        dragged = true
        let origin = CGPoint(x: pressOrigin.x + dx, y: pressOrigin.y + dy)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) ?? window.screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        window.setFrameOrigin(PetPlacement(origin: origin, screen: area, size: window.frame.size)
            .origin(screen: area, size: window.frame.size))
    }

    override func mouseUp(with event: NSEvent) {
        guard pressLocation != nil else { return }
        pressLocation = nil
        updateMotion()
        if dragged { recordPosition() } else { openCalendar() }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let open = menu.addItem(withTitle: "打开周日历", action: #selector(openFromMenu), keyEquivalent: "")
        let hide = menu.addItem(withTitle: "隐藏银桑", action: #selector(hideFromMenu), keyEquivalent: "")
        open.target = self; hide.target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func openFromMenu() { openCalendar() }
    @objc private func hideFromMenu() { hidePet() }
}

@MainActor
final class DesktopPet: NSObject, ObservableObject {
    @Published private(set) var isVisible = false
    private var panel: PetPanel?
    private var canvas: PetCanvas?
    private var openCalendar: (() -> Void)?
    private var configured = false
    private let defaults = UserDefaults.standard
    private let hiddenKey = "desktopPet.hidden"
    private let positionKey = "desktopPet.position"

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(restorePosition),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func configure(openCalendar: @escaping () -> Void) {
        self.openCalendar = openCalendar
        guard !configured else { return }
        configured = true
        if !defaults.bool(forKey: hiddenKey) { show() }
    }

    func show() {
        if panel == nil {
            guard let url = Bundle.main.url(forResource: "GinsanPet", withExtension: "png"), let art = PetArt(url) else { return }
            let sip = Bundle.main.url(forResource: "GinsanSip", withExtension: "png").flatMap(PetArt.init)
            let view = PetCanvas(art: art, sip: sip, openCalendar: { [weak self] in self?.openCalendar?() },
                                 hidePet: { [weak self] in self?.hide() }, recordPosition: { [weak self] in self?.savePosition() })
            let window = PetPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.title = "银桑桌宠"
            window.isFloatingPanel = true
            window.level = .floating
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.isExcludedFromWindowsMenu = true
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            window.contentView = view
            panel = window
            canvas = view
        }
        defaults.set(false, forKey: hiddenKey)
        guard !isVisible else { return }
        restorePosition()
        panel?.orderFrontRegardless()
        canvas?.setShown(true)
        isVisible = true
    }

    func hide() {
        defaults.set(true, forKey: hiddenKey)
        panel?.orderOut(nil)
        canvas?.setShown(false)
        isVisible = false
    }

    private func screenID(_ screen: NSScreen) -> Int {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? -1
    }

    private func savePosition() {
        guard let panel, let screen = panel.screen else { return }
        let position = PetPlacement(origin: panel.frame.origin, screen: screen.visibleFrame, size: panel.frame.size)
        defaults.set(["display": screenID(screen), "x": Double(position.horizontal), "y": Double(position.vertical)], forKey: positionKey)
    }

    @objc private func restorePosition() {
        guard let panel, let mainScreen = NSScreen.main else { return }
        let size = panel.frame.size
        if let values = defaults.dictionary(forKey: positionKey), let id = values["display"] as? Int,
           let x = values["x"] as? Double, let y = values["y"] as? Double, x.isFinite, y.isFinite {
            let screen = NSScreen.screens.first(where: { screenID($0) == id }) ?? mainScreen
            panel.setFrameOrigin(PetPlacement(horizontal: x, vertical: y).origin(screen: screen.visibleFrame, size: size))
            return
        }
        let area = mainScreen.visibleFrame
        let inset = area.insetBy(dx: 12, dy: 12)
        let windows = NSApp.windows.filter { $0.isVisible && !$0.isMiniaturized && $0.level == .normal && $0.canBecomeMain }
        let candidates = [CGPoint(x: inset.maxX - size.width, y: inset.minY), CGPoint(x: inset.minX, y: inset.minY),
                          CGPoint(x: inset.maxX - size.width, y: inset.maxY - size.height), CGPoint(x: inset.minX, y: inset.maxY - size.height)]
        func overlap(_ origin: CGPoint) -> CGFloat {
            let frame = CGRect(origin: origin, size: size)
            return windows.reduce(0) { total, window in
                let intersection = frame.intersection(window.frame)
                return total + (intersection.isNull ? 0 : intersection.width * intersection.height)
            }
        }
        let corner = candidates.min { overlap($0) < overlap($1) } ?? candidates[0]
        panel.setFrameOrigin(PetPlacement(origin: corner, screen: area, size: size).origin(screen: area, size: size))
    }
}
