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
    var carries: (Bool) -> Bool = { _ in false }
    var lands: (Pasted) -> Bool = { _ in false }
    private var pulling = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        registerForDraggedTypes([])
    }

    override func registerForDraggedTypes(_ types: [NSPasteboard.PasteboardType]) {
        super.registerForDraggedTypes(Array(Set(types + registeredDraggedTypes + Pasted.types)))
    }

    override func unregisterDraggedTypes() {
        super.unregisterDraggedTypes()
        registerForDraggedTypes([])
    }

    override func draggingEntered(_ drag: NSDraggingInfo) -> NSDragOperation { over(drag) }
    override func draggingUpdated(_ drag: NSDraggingInfo) -> NSDragOperation { over(drag) }
    override func draggingExited(_ drag: NSDraggingInfo?) { leaves() }
    override func draggingEnded(_ drag: NSDraggingInfo) { leaves() }
    override func prepareForDragOperation(_ drag: NSDraggingInfo) -> Bool { true }
    override func concludeDragOperation(_ drag: NSDraggingInfo?) {}
    override func performDragOperation(_ drag: NSDraggingInfo) -> Bool { lands(Pasted.read(drag.draggingPasteboard)) }

    private func leaves() {
        _ = carries(false)
        moved()
    }

    private func over(_ drag: NSDraggingInfo) -> NSDragOperation {
        moved()
        let types = drag.draggingPasteboard.types ?? []
        return carries(Pasted.types.contains(where: types.contains)) ? .copy : []
    }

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
    private var pointed: Edges?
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
        host.grab = { [weak self] in self?.grab() }
        host.pull = { [weak self] in
            guard let self else { return }
            if self.dock.pulling != nil { self.dock.pull(to: self.pointOnScreen()) } else { self.dock.drag(to: self.pointOnScreen()) }
        }
        host.carries = { [weak self] in self?.dock.offer($0) ?? false }
        host.lands = { [weak self] in self?.dock.receive($0) ?? false }
        host.drop = { [weak self] in
            self?.dock.letGo()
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
        guard dock.drag == nil else { return false }
        switch dock.zone(u: u, v: v) {
        case .grip, .edge: return true
        default: return false
        }
    }

    private func grab() {
        let (u, v) = dock.stage.layout.fromWindow(pointInWindow())
        if case .edge(let edges) = dock.zone(u: u, v: v) { dock.grasp(edges) } else { dock.grab(at: pointOnScreen()) }
    }

    private func point(_ edges: Edges?) {
        guard edges != pointed else { return }
        pointed = edges
        guard let edges else { return NSCursor.arrow.set() }
        let side = dock.placement != .top
        if edges.far, edges.low || edges.high { NSCursor.crosshair.set() } else if edges.far == side { NSCursor.resizeLeftRight.set() } else { NSCursor.resizeUpDown.set() }
    }

    private func pointerMoved() {
        if dock.drag != nil || dock.pulling != nil, NSEvent.pressedMouseButtons & 1 == 0 {
            dock.letGo()
            dock.drop()
        }
        guard watchesPointer, dock.drag == nil, dock.pulling == nil else { return }
        let point = pointInWindow()
        dock.pointer(at: point)
        self.point(dock.edge)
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
