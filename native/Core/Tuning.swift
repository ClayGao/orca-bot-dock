import CoreGraphics
import Foundation

struct SpringSpec: Equatable {
    var response: Double
    var damping: Double
}

enum Tuning {
    static let openDelay = 0.11
    static let switchDelay = 0.13
    static let leaveDelay = 0.30
    static let sweepSpeed = 1100.0
    static let sweepRetry = 0.05

    static let depthOpen = SpringSpec(response: 0.40, damping: 0.84)
    static let lengthOpen = SpringSpec(response: 0.46, damping: 0.80)
    static let depthClose = SpringSpec(response: 0.34, damping: 0.96)
    static let lengthClose = SpringSpec(response: 0.30, damping: 0.98)
    static let home = SpringSpec(response: 0.17, damping: 1.0)
    static let travel = SpringSpec(response: 0.42, damping: 0.86)
    static let tray = SpringSpec(response: 0.42, damping: 0.86)
    static let drop = SpringSpec(response: 0.38, damping: 0.78)
    static let slideOut = SpringSpec(response: 0.40, damping: 0.86)
    static let slideAway = SpringSpec(response: 0.24, damping: 1.0)
    static let resize = SpringSpec(response: 0.42, damping: 0.92)
    static let swap = SpringSpec(response: 0.30, damping: 1.0)
    static let lift = SpringSpec(response: 0.26, damping: 0.78)
    static let sheet = SpringSpec(response: 0.28, damping: 1.0)
    static let reducedFade = 0.14

    static let contentStart = 0.02
    static let contentEnd = 0.22
    static let contentIn = SpringSpec(response: 0.12, damping: 1.0)
    static let contentOut = SpringSpec(response: 0.10, damping: 1.0)
    static let contentShift = 10.0
    static let magnet = 16.0
    static let dragStart = 3.0
    static let edgeBias = 0.04
    static let liftScale = 0.08
    static let ringStart = 0.6
    static let ringSoft = 0.35
    static let ringClear = 0.92

    static let settleDistance = 0.02
    static let settleSpeed = 0.4
    static let longestStep = 1.0 / 20.0

    static let agentsEvery = 10.0
    static let agentsEveryOpen = 2.5
    static let itemsEvery = 20.0
    static let chatsEvery = 60.0
    static let botsEvery = 300.0
    static let botsEveryMissing = 120.0
    static let farAgentsEvery = 20.0
    static let farAgentsEveryOpen = 5.0
    static let farItemsEvery = 60.0
    static let farChatsEvery = 120.0
    static let awayRetry = 30.0
    static let awaySlowest = 300.0
    static let talkEveryWorking = 0.7
    static let talkEveryQuiet = 2.5
    static let slowestRetry = 60.0
    static let readTimeout = 15.0
    static let answerHold = 3
    static let tapGuard = 0.4
    static let answerReuse = 1.5
    static let sendTimeout = 75.0
    static let orphanChecks = [0.6, 2.0, 5.0]
    static let orphanEvery = 45.0
}

enum Size {
    static let sideTrayDepth = 56.0
    static let sideAvatar = 36.0
    static let sideGap = 17.0
    static let sidePad = 14.0
    static let sideDialogLength = 540.0
    static let sideDialogDepth = 440.0

    static let topTrayDepth = 36.0
    static let topAvatar = 24.0
    static let topGap = 9.0
    static let topPad = 14.0
    static let topDialogLength = 460.0
    static let topDialogDepth = 560.0

    static let trayRadius = 17.0
    static let topTrayRadius = 14.0
    static let dialogRadius = 28.0
    static let edgeFillet = 13.0
    static let topEdgeFillet = 8.0
    static let jointRadius = 14.0
    static let shortest = 300.0
    static let narrowest = 340.0
    static let large = CGSize(width: 680, height: 780)
    static let edgeReach = 5.0
    static let shadowRoom = 64.0
    static let endRoom = 54.0

    static let tileCorner = 0.31
    static let ringGap = 3.0
    static let ringLine = 2.0
    static let topRingGap = 2.0
    static let topRingLine = 1.5

    static let gripRadius = 20.0
    static let topGripRadius = 13.0
    static let gripGap = 8.0
    static let gripWidth = 4.0
    static let gripReach = 10.0
}
