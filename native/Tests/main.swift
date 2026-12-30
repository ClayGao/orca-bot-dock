import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let picked = CommandLine.arguments.dropFirst().first
NSApplication.shared.setActivationPolicy(.prohibited)
Task { @MainActor in
    let groups: [(String, () async -> Void)] = [("motion", motionTests), ("text", textTests), ("orca", orcaTests), ("dock", dockTests), ("shape", shapeTests), ("remote", remoteTests), ("answer", answerTests), ("input", inputTests), ("ring", ringTests)]
    for (name, run) in groups where picked == nil || picked == name { await run() }
    print("\(Check.count) checks, \(Check.failures) failed")
    exit(Check.failures == 0 && Check.count > 0 ? 0 : 1)
}
RunLoop.main.run()
