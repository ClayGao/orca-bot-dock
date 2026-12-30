import Foundation

struct Spring: Equatable {
    var value: Double
    var velocity: Double = 0
    var target: Double
    var spec: SpringSpec

    init(_ value: Double, spec: SpringSpec) {
        self.value = value
        self.target = value
        self.spec = spec
    }

    mutating func aim(_ target: Double, spec: SpringSpec? = nil) {
        self.target = target
        if let spec { self.spec = spec }
    }

    mutating func snap(_ value: Double) {
        self.value = value
        target = value
        velocity = 0
    }

    func settled(scale: Double = 1) -> Bool {
        abs(value - target) < Tuning.settleDistance * scale && abs(velocity) < Tuning.settleSpeed * scale
    }

    mutating func step(_ dt: Double, scale: Double = 1) {
        guard dt > 0 else { return }
        if settled(scale: scale) {
            value = target
            velocity = 0
            return
        }
        let omega = 2 * Double.pi / spec.response
        let zeta = spec.damping
        let y0 = value - target
        let v0 = velocity
        if zeta < 1 {
            let damped = omega * (1 - zeta * zeta).squareRoot()
            let decay = exp(-zeta * omega * dt)
            let b = (v0 + zeta * omega * y0) / damped
            let c = cos(damped * dt)
            let s = sin(damped * dt)
            value = target + decay * (y0 * c + b * s)
            velocity = decay * ((b * damped - zeta * omega * y0) * c - (y0 * damped + zeta * omega * b) * s)
        } else {
            let decay = exp(-omega * dt)
            let b = v0 + omega * y0
            value = target + (y0 + b * dt) * decay
            velocity = (b - omega * (y0 + b * dt)) * decay
        }
    }
}

func smoothstep(_ low: Double, _ high: Double, _ x: Double) -> Double {
    let t = min(1, max(0, (x - low) / (high - low)))
    return t * t * (3 - 2 * t)
}

func clamp(_ x: Double, _ low: Double, _ high: Double) -> Double {
    low > high ? (low + high) / 2 : min(high, max(low, x))
}
