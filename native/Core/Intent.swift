import Foundation

struct Edges: Equatable {
    var far = false
    var low = false
    var high = false

    var any: Bool { far || low || high }
}

enum Zone: Equatable {
    case avatar(Int)
    case tray
    case grip
    case dialog
    case edge(Edges)
    case outside
}

enum IntentMove: Equatable {
    case none
    case open(Int)
    case close
}

struct Intent {
    private(set) var open: Int?
    private(set) var pinned = false
    private var zone = Zone.outside
    private var deadline: Double?
    private var muted: Zone?
    private var last: (x: Double, y: Double, at: Double)?
    private var speed = 0.0
    private var inward = false

    var wakeAt: Double? { deadline }

    mutating func pointer(_ next: Zone, u: Double, v: Double, at now: Double) {
        if let last {
            let dt = now - last.at
            if dt > 0.0005 {
                let du = u - last.x
                let dv = v - last.y
                speed = dt > 0.12 ? 0 : (du * du + dv * dv).squareRoot() / dt
                inward = dv > 0.5 && dv > abs(du) * 0.7
                self.last = (u, v, now)
            }
        } else {
            last = (u, v, now)
        }
        guard next != zone else { return }
        zone = next
        if muted != nil, muted != next { muted = nil }
        plan(now)
    }

    private mutating func plan(_ now: Double) {
        deadline = nil
        switch zone {
        case .avatar(let slot):
            if muted == zone || pinned && open != slot || open == slot { return }
            deadline = now + (open == nil ? Tuning.openDelay : Tuning.switchDelay)
        case .tray, .grip, .dialog, .edge:
            return
        case .outside:
            last = nil
            if open != nil, !pinned { deadline = now + Tuning.leaveDelay }
        }
    }

    mutating func tick(_ now: Double) -> IntentMove {
        guard let due = deadline, now + 0.0005 >= due else { return .none }
        deadline = nil
        switch zone {
        case .avatar(let slot):
            let resting = last.map { now - $0.at > 0.03 } ?? true
            if !resting, speed > Tuning.sweepSpeed || (open != nil && inward) {
                deadline = now + Tuning.sweepRetry
                return .none
            }
            open = slot
            return .open(slot)
        case .outside:
            guard open != nil, !pinned else { return .none }
            open = nil
            return .close
        case .tray, .grip, .dialog, .edge:
            return .none
        }
    }

    mutating func click(_ slot: Int, at now: Double) -> IntentMove {
        deadline = nil
        if open == slot, pinned { return dismiss() }
        open = slot
        pinned = true
        return .open(slot)
    }

    mutating func pin() {
        guard open != nil else { return }
        pinned = true
        deadline = nil
    }

    mutating func present(_ slot: Int) -> IntentMove {
        deadline = nil
        open = slot
        pinned = true
        return .open(slot)
    }

    mutating func dismiss() -> IntentMove {
        deadline = nil
        guard open != nil else { return .none }
        muted = zone == .outside ? nil : zone
        open = nil
        pinned = false
        return .close
    }

    mutating func remap(_ change: (Int) -> Int?) {
        if let slot = open {
            open = change(slot)
            if open == nil { pinned = false }
        }
        if case .avatar = zone { zone = .tray; deadline = nil }
    }
}
