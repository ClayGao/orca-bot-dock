import AppKit
import Carbon.HIToolbox
import QuartzCore
import SwiftUI

final class DockPanel: NSPanel {
    var mayType = true

    init() {
        super.init(contentRect: CGRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        isMovable = false
        title = "Bot Dock"
    }

    override var canBecomeKey: Bool { mayType }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}

final class DockHost: NSHostingView<DockView> {
    var moved: () -> Void = {}
    var options: (CGPoint) -> Void = { _ in }
    var grips: (CGPoint) -> Bool = { _ in false }
    var grab: () -> Void = {}
    var pull: () -> Void = {}
    var drop: () -> Void = {}
    private var pulling = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self && area.userInfo?["dock"] != nil { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: ["dock": true]))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        moved()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        moved()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        moved()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        grips(superview.map { convert(point, from: $0) } ?? point) ? self : super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        pulling = grips(convert(event.locationInWindow, from: nil))
        if pulling { grab() } else { super.mouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        if pulling { pull() } else { super.mouseDragged(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
        if pulling { pulling = false; drop() } else { super.mouseUp(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) { options(convert(event.locationInWindow, from: nil)) }
}

@MainActor
final class EscapeKey {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let pressed: () -> Void

    init(_ pressed: @escaping () -> Void) { self.pressed = pressed }

    func set(_ on: Bool) {
        if on == (key != nil) { return }
        if !on {
            if let key { UnregisterEventHotKey(key) }
            key = nil
            return
        }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                guard let context else { return noErr }
                let owner = Unmanaged<EscapeKey>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { owner.pressed() }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x42444F43, id: 1), GetApplicationEventTarget(), 0, &key)
    }
}

@MainActor
final class PanelController: NSObject {
    let dock: Dock
    private let panel = DockPanel()
    private var host: DockHost!
    private var link: CADisplayLink?
    private var last: Double?
    private var monitors: [Any] = []
    private var wake: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []
    private var chosenDisplay: String?
    private lazy var escape = EscapeKey { [weak self] in self?.dock.close() }
    var onFrame: ((CADisplayLink) -> Void)?
    var watchesPointer = true

    init(dock: Dock, display: String?) {
        self.dock = dock
        chosenDisplay = display
        super.init()
        host = DockHost(rootView: DockView(dock: dock, store: dock.store))
        host.sizingOptions = []
        panel.contentView = host
        host.moved = { [weak self] in self?.pointerMoved() }
        host.options = { [weak self] in self?.rightClick($0) }
        host.grips = { [weak self] in self?.grips($0) ?? false }
        host.grab = { [weak self] in self.map { $0.dock.grab(at: $0.pointOnScreen()) } }
        host.pull = { [weak self] in self.map { $0.dock.drag(to: $0.pointOnScreen()) } }
        host.drop = { [weak self] in
            self?.dock.drop()
            self?.pointerMoved()
        }
        dock.onMotion = { [weak self] in self?.animate() }
        dock.onRelease = { [weak self] in self?.releaseKeyboard() }
        dock.onWake = { [weak self] in self?.schedule($0) }
    }

    static func screen(named name: String?) -> NSScreen? {
        NSScreen.screens.first { name != nil && $0.localizedName == name } ?? NSScreen.screens.first
    }

    static func surroundings(display: String?) -> Surroundings {
        let screen = screen(named: display)
        var notch: Notch?
        if let screen, screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notch = Notch(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        let names = NSScreen.screens.map(\.localizedName)
        return Surroundings(screen: screen?.frame.size ?? CGSize(width: 1440, height: 900), notch: notch, displays: names, display: display.flatMap(names.firstIndex(of:)))
    }

    func choose(display index: Int?) -> String? {
        chosenDisplay = index.flatMap { NSScreen.screens.indices.contains($0) ? NSScreen.screens[$0].localizedName : nil }
        surroundingsChanged()
        return chosenDisplay
    }

    func show() {
        fit()
        panel.orderFrontRegardless()
        if watchesPointer { watch() }
        dock.setVisible(true)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.surroundingsChanged() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dock.setReduced(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) }
        })
    }

    private func surroundingsChanged() {
        dock.surround(Self.surroundings(display: chosenDisplay))
        fit()
        animate()
    }

    private func fit() {
        guard let screen = Self.screen(named: chosenDisplay) else { return }
        let layout = dock.stage.layout
        let frame = CGRect(origin: layout.origin(on: screen.frame), size: layout.window)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private func watch() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in MainActor.assumeIsolated { self?.pointerMoved() } }) { monitors.append(monitor) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in MainActor.assumeIsolated { self?.clickedElsewhere() } }) { monitors.append(monitor) }
    }

    private func pointInWindow() -> CGPoint {
        let mouse = NSEvent.mouseLocation
        return CGPoint(x: mouse.x - panel.frame.minX, y: panel.frame.maxY - mouse.y)
    }

    private func pointOnScreen() -> CGPoint {
        let mouse = NSEvent.mouseLocation
        let screen = Self.screen(named: chosenDisplay)?.frame ?? .zero
        return CGPoint(x: mouse.x - screen.minX, y: screen.maxY - mouse.y)
    }

    private func grips(_ point: CGPoint) -> Bool {
        let (u, v) = dock.stage.layout.fromWindow(point)
        return dock.drag == nil && dock.zone(u: u, v: v) == .grip
    }

    private func pointerMoved() {
        if dock.drag != nil, NSEvent.pressedMouseButtons & 1 == 0 { dock.drop() }
        guard watchesPointer, dock.drag == nil else { return }
        let point = pointInWindow()
        dock.pointer(at: point)
        updateReach(point)
    }

    private func updateReach(_ point: CGPoint) {
        guard dock.drag == nil else {
            panel.ignoresMouseEvents = false
            return
        }
        let (u, v) = dock.stage.layout.fromWindow(point)
        let inside = dock.zone(u: u, v: v) != .outside
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        escape.set(inside && dock.stage.open != nil && dock.intent.pinned && !panel.isKeyWindow)
    }

    private func clickedElsewhere() {
        let (u, v) = dock.stage.layout.fromWindow(pointInWindow())
        if dock.stage.open != nil, dock.zone(u: u, v: v) == .outside { dock.close() }
    }

    private func rightClick(_ point: CGPoint) {
        let (u, v) = dock.stage.layout.fromWindow(point)
        if case .avatar(let slot) = dock.zone(u: u, v: v) { dock.present(slot, sheet: .options) }
    }

    private func releaseKeyboard() {
        escape.set(false)
        guard panel.isKeyWindow else { return }
        panel.makeFirstResponder(nil)
        panel.mayType = false
        panel.orderOut(nil)
        panel.orderFrontRegardless()
        panel.mayType = true
    }

    private func schedule(_ at: Double?) {
        wake?.cancel()
        wake = nil
        guard let at else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(0, at - dock.clock()), leeway: .milliseconds(4))
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.dock.wake() } }
        timer.resume()
        wake = timer
    }

    private func animate() {
        guard link == nil, !dock.stage.still else { return }
        let next = host.displayLink(target: self, selector: #selector(tick))
        let top = Float((panel.screen ?? NSScreen.main)?.maximumFramesPerSecond ?? 60)
        next.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, top), maximum: top, preferred: top)
        last = nil
        link = next
        next.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        let dt = last.map { now - $0 } ?? link.duration
        last = now
        dock.step(dt)
        fit()
        onFrame?(link)
        if dock.stage.still {
            link.invalidate()
            self.link = nil
            if watchesPointer { updateReach(pointInWindow()) }
        }
    }
}
