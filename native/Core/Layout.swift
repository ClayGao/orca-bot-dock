import CoreGraphics
import Foundation

enum Placement: String, CaseIterable, Codable {
    case left, right, top
}

struct Notch: Equatable {
    var width: Double
    var height: Double
}

struct Slot: Equatable {
    var center: Double
    var reach: ClosedRange<Double>
}

struct DockLayout: Equatable {
    var placement: Placement
    var window: CGSize
    var trayLow: Double
    var trayHigh: Double
    var trayDepth: Double
    var avatar: Double
    var slots: [Slot]
    var labelCenter: Double?
    var labelWidth: Double
    var dialogLength: Double
    var dialogDepth: Double
    var trayRadius: Double
    var fillet: Double
    var notch: Notch?
    var chosen = false

    var along: Double { placement == .top ? window.width : window.height }
    var isTop: Bool { placement == .top }

    static func make(placement: Placement, count: Int, screen: CGSize, notch: Notch?, labelWidth: Double, spot: Double = 0.5, dialog: CGSize? = nil, windowFor: CGSize? = nil) -> DockLayout {
        var layout = plain(placement: placement, count: count, screen: screen, notch: notch, labelWidth: labelWidth, spot: spot)
        guard dialog != nil || windowFor != nil else { return layout }
        let most = room(placement, on: screen, layout: layout)
        func fit(_ size: CGSize) -> CGSize {
            CGSize(width: clamp(size.width, Size.narrowest, most.width), height: clamp(size.height, min(Size.shortest, most.height), most.height))
        }
        if let size = dialog.map(fit) {
            if layout.isTop {
                layout.dialogLength = max(size.width, layout.dialogLength > Size.topDialogLength ? layout.dialogLength : layout.trayHigh - layout.trayLow + 24)
                layout.dialogDepth = layout.trayDepth + size.height
            } else {
                layout.dialogDepth = layout.trayDepth + size.width
                layout.dialogLength = size.height
            }
            layout.chosen = true
        }
        let held = windowFor.map(fit) ?? .zero
        if layout.isTop {
            layout.window.height = max(layout.dialogDepth, layout.trayDepth + held.height) + Size.shadowRoom
        } else {
            layout.window.width = max(layout.dialogDepth, layout.trayDepth + held.width) + Size.shadowRoom
        }
        return layout
    }

    private static func room(_ placement: Placement, on screen: CGSize, layout: DockLayout) -> CGSize {
        placement == .top
            ? CGSize(width: layout.along - Size.shadowRoom * 1.5, height: screen.height - 90 - layout.trayDepth)
            : CGSize(width: screen.width * 0.72 - layout.trayDepth, height: layout.along - Size.shadowRoom * 1.5)
    }

    var dialogSize: CGSize { isTop ? CGSize(width: dialogLength, height: tallest) : CGSize(width: dialogDepth - trayDepth, height: dialogLength) }

    private static func plain(placement: Placement, count: Int, screen: CGSize, notch: Notch?, labelWidth: Double, spot: Double) -> DockLayout {
        let shown = max(1, count)
        if placement == .top {
            let room = min(screen.width - 80, 860)
            let sizes = [1, 0.85, 0.7, 0.55, 0.42].map { top(count: shown, scale: $0, screen: screen, notch: notch, labelWidth: labelWidth, spot: spot) }
            return sizes.first { $0.trayHigh - $0.trayLow <= room } ?? sizes[4]
        }
        return side(placement: placement, count: shown, screen: screen, spot: spot)
    }

    private static func side(placement: Placement, count: Int, screen: CGSize, spot: Double) -> DockLayout {
        let along = max(240, screen.height - 80)
        let length = min(Size.sideDialogLength, along - Size.shadowRoom * 1.5)
        let wanted = Double(count) * Size.sideAvatar + Double(count - 1) * Size.sideGap + 2 * Size.sidePad
        let tray = min(wanted, along - 2 * Size.endRoom)
        let shrink = wanted > tray ? (tray - 2 * Size.sidePad) / (wanted - 2 * Size.sidePad) : 1
        let avatar = Size.sideAvatar * shrink
        let pitch = (Size.sideAvatar + Size.sideGap) * shrink
        let low = middle(spot, of: along, length: tray) - tray / 2
        let first = low + Size.sidePad + avatar / 2
        let depth = min(Size.sideDialogDepth, screen.width - 160)
        return DockLayout(
            placement: placement,
            window: CGSize(width: depth + Size.shadowRoom, height: along),
            trayLow: low,
            trayHigh: low + tray,
            trayDepth: Size.sideTrayDepth,
            avatar: avatar,
            slots: slots(centers: (0..<count).map { first + Double($0) * pitch }, pitch: pitch),
            labelCenter: nil,
            labelWidth: 0,
            dialogLength: length,
            dialogDepth: depth,
            trayRadius: Size.trayRadius,
            fillet: Size.edgeFillet,
            notch: nil
        )
    }

    private static func top(count: Int, scale: Double, screen: CGSize, notch screenNotch: Notch?, labelWidth: Double, spot: Double) -> DockLayout {
        let along = screen.width - 40
        let wanted = clamp(spot, 0, 1) * along
        let bare = 2 * Size.topPad + Double(count) * (Size.topAvatar + Size.topGap) * scale + labelWidth
        let notch = screenNotch.flatMap { abs(wanted - along / 2) < ($0.width + bare) / 2 + Size.gripRadius ? $0 : nil }
        let avatar = (Size.topAvatar - (notch == nil ? 0 : 2)) * scale
        let gap = Size.topGap * scale
        let pitch = avatar + gap
        let row = { (n: Int) in n == 0 ? 0 : Double(n) * avatar + Double(n - 1) * gap }
        let labelRoom = labelWidth > 0 ? labelWidth + Size.topGap + 2 : 0
        var middle = along / 2
        var low: Double
        var high: Double
        var centers: [Double] = []
        var label: Double?
        if let notch {
            let left = count <= 4 ? count : (count + 1) / 2
            let right = count - left
            let half = notch.width / 2
            let leftWing = Size.topPad + row(left) + Size.topGap
            let rightInner = row(right) + (right > 0 && labelRoom > 0 ? labelRoom : labelWidth)
            let rightWing = rightInner > 0 ? Size.topGap + rightInner + Size.topPad : leftWing
            low = middle - half - leftWing
            high = middle + half + rightWing
            let leftStart: Double = low + Size.topPad + avatar / 2
            let rightStart: Double = middle + half + Size.topGap + avatar / 2
            for i in 0..<left { centers.append(leftStart + Double(i) * pitch) }
            for i in 0..<right { centers.append(rightStart + Double(i) * pitch) }
            if labelWidth > 0 { label = high - Size.topPad - labelWidth / 2 }
        } else {
            let length = 2 * Size.topPad + row(count) + labelRoom
            middle = self.middle(spot, of: along, length: length)
            low = middle - length / 2
            high = middle + length / 2
            let start: Double = low + Size.topPad + avatar / 2
            for i in 0..<count { centers.append(start + Double(i) * pitch) }
            if labelWidth > 0 { label = high - Size.topPad - labelWidth / 2 - 1 }
        }
        let widest = max(middle - low, high - middle) * 2
        let depth = min(Size.topDialogDepth, screen.height - 120)
        return DockLayout(
            placement: .top,
            window: CGSize(width: along, height: depth + Size.shadowRoom),
            trayLow: low,
            trayHigh: high,
            trayDepth: notch?.height ?? Size.topTrayDepth,
            avatar: avatar,
            slots: slots(centers: centers, pitch: pitch),
            labelCenter: label,
            labelWidth: labelWidth,
            dialogLength: min(along - 40, max(Size.topDialogLength, widest + 24)),
            dialogDepth: depth,
            trayRadius: Size.topTrayRadius,
            fillet: Size.topEdgeFillet,
            notch: notch
        )
    }

    private static func middle(_ spot: Double, of along: Double, length: Double) -> Double {
        let edge = length / 2 + Size.endRoom
        return edge < along / 2 ? clamp(spot * along, edge, along - edge) : along / 2
    }

    private static func slots(centers: [Double], pitch: Double) -> [Slot] {
        centers.map { Slot(center: $0, reach: ($0 - pitch / 2)...($0 + pitch / 2)) }
    }

    var restHalf: Double { !isTop && slots.count == 1 ? (trayHigh - trayLow) / 2 : avatar / 2 }
    var wide: Double { isTop ? dialogLength : dialogDepth - trayDepth }
    var tallest: Double { isTop ? dialogDepth - trayDepth : dialogLength }
    var shortest: Double { min(Size.shortest, tallest) }

    func dialogCenter(slot index: Int, length: Double? = nil) -> Double {
        guard isTop || slots.indices.contains(index) else { return along / 2 }
        return dialogCenter(near: isTop ? 0 : slots[index].center, length: length)
    }

    func dialogCenter(near wanted: Double, length: Double? = nil) -> Double {
        let half = (length ?? dialogLength) / 2
        let margin = Size.shadowRoom * 0.75
        if isTop { return notch != nil || 2 * (half + margin) > along ? along / 2 : clamp((trayLow + trayHigh) / 2, half + margin, along - half - margin) }
        let covers = 2 * half >= trayHigh - trayLow + 12
        let low = max(half + margin, covers ? trayHigh + 6 - half : 0)
        let high = min(along - half - margin, covers ? trayLow - 6 + half : along)
        return clamp(wanted, low, high)
    }

    func toWindow(_ u: Double, _ v: Double) -> CGPoint {
        switch placement {
        case .left: CGPoint(x: v, y: u)
        case .right: CGPoint(x: window.width - v, y: u)
        case .top: CGPoint(x: u, y: v)
        }
    }

    func fromWindow(_ p: CGPoint) -> (u: Double, v: Double) {
        switch placement {
        case .left: (p.y, p.x)
        case .right: (p.y, window.width - p.x)
        case .top: (p.x, p.y)
        }
    }

    var spot: Double { notch != nil ? 0.5 : (trayLow + trayHigh) / 2 / along }

    func along(of point: CGPoint, on screen: CGSize) -> Double {
        isTop ? point.x - (screen.width - along) / 2 : point.y - (screen.height - along) / 2
    }

    private var scale: Double { avatar / (isTop ? Size.topAvatar : Size.sideAvatar) }
    var ringGap: Double { max(1, (isTop ? Size.topRingGap : Size.ringGap) * scale) }
    var ringLine: Double { max(1, (isTop ? Size.topRingLine : Size.ringLine) * scale) }

    var gripRadius: Double { isTop ? Size.topGripRadius : Size.gripRadius }
    var gripLead: Double { Size.gripGap + gripRadius * 0.3 }

    func gripDistance(u: Double, v: Double, trayHigh: Double) -> Double {
        let du = u - trayHigh - Size.gripGap - gripRadius
        let dv = v - Size.gripGap - gripRadius
        if du <= 0, dv <= 0 { return abs((du * du + dv * dv).squareRoot() - gripRadius) }
        let toEdgeEnd = (du * du + (dv + gripRadius) * (dv + gripRadius)).squareRoot()
        let toTrayEnd = ((du + gripRadius) * (du + gripRadius) + dv * dv).squareRoot()
        return min(toEdgeEnd, toTrayEnd)
    }

    static func nearest(to point: CGPoint, on screen: CGSize, from current: Placement) -> Placement {
        let far = { (place: Placement) -> Double in
            let away = switch place {
            case .left: point.x / screen.width
            case .right: 1 - point.x / screen.width
            case .top: point.y / screen.height
            }
            return place == current ? away - Tuning.edgeBias : away
        }
        return Placement.allCases.min { far($0) < far($1) } ?? current
    }

    func origin(on screen: CGRect) -> CGPoint {
        switch placement {
        case .left: CGPoint(x: screen.minX, y: screen.midY - window.height / 2)
        case .right: CGPoint(x: screen.maxX - window.width, y: screen.midY - window.height / 2)
        case .top: CGPoint(x: screen.midX - window.width / 2, y: screen.maxY - window.height)
        }
    }
}
