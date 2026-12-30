import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
signal(SIGPIPE, SIG_IGN)
MainActor.assumeIsolated { Entry.start(Array(CommandLine.arguments.dropFirst())) }
