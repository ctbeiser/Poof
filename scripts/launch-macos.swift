import AppKit

let bundleID = "me.whydontyoulove.PoofMac"

struct LaunchError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func verify(_ app: URL) throws {
    guard Bundle(url: app)?.bundleIdentifier == bundleID else {
        throw LaunchError("Expected Poof at \(app.path)")
    }
    let check = try Process.run(
        URL(fileURLWithPath: "/usr/bin/codesign"),
        arguments: ["--verify", "--deep", "--strict", app.path]
    )
    check.waitUntilExit()
    guard check.terminationStatus == 0 else {
        throw LaunchError("Signature verification failed for \(app.path)")
    }
}

// A second menu bar instance would install another global gesture listener.
@MainActor
func stopRunningCopies() async throws {
    let copies = [bundleID, "me.whydontyoulove.CayenneMac"].flatMap {
        NSRunningApplication.runningApplications(withBundleIdentifier: $0)
    }
    for copy in copies { copy.terminate() }
    for _ in 0..<50 {
        if copies.allSatisfy(\.isTerminated) { return }
        try await Task.sleep(for: .milliseconds(100))
    }
    let name = copies.first(where: { !$0.isTerminated })?.localizedName ?? "Poof"
    throw LaunchError("\(name) is still running. Quit it from the menu bar and retry.")
}

@MainActor
func install(_ source: URL, in folder: URL) async throws -> URL {
    let files = FileManager.default
    let target = folder.appendingPathComponent("Poof.app", isDirectory: true)
    try files.createDirectory(at: folder, withIntermediateDirectories: true)
    let exists = files.fileExists(atPath: target.path)
    guard source.resolvingSymlinksInPath().path != target.resolvingSymlinksInPath().path,
          (try? files.destinationOfSymbolicLink(atPath: target.path)) == nil,
          !exists || Bundle(url: target)?.bundleIdentifier == bundleID else {
        throw LaunchError("Refusing to replace \(target.path). Choose a different INSTALL_DIR.")
    }

    // Stage on the destination volume so an interrupted copy leaves the old app intact.
    let staging = try files.url(
        for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true
    )
    defer { try? files.removeItem(at: staging) }
    let staged = staging.appendingPathComponent(target.lastPathComponent)
    try files.copyItem(at: source, to: staged)
    try verify(staged)
    try await stopRunningCopies()
    if exists {
        _ = try files.replaceItemAt(target, withItemAt: staged, options: .usingNewMetadataOnly)
    } else {
        try files.moveItem(at: staged, to: target)
    }
    print("Installed \(target.path)")
    return target
}

do {
    guard let path = CommandLine.arguments.dropFirst().first else {
        throw LaunchError("Use scripts/run-macos.sh or scripts/install-macos.sh.")
    }
    let source = URL(fileURLWithPath: path)
    try verify(source)
    let app: URL
    if CommandLine.arguments.last == "--install" {
        guard let directory = ProcessInfo.processInfo.environment["INSTALL_DIR"], !directory.isEmpty else {
            throw LaunchError("Missing INSTALL_DIR. Use scripts/install-macos.sh.")
        }
        app = try await install(source, in: URL(fileURLWithPath: directory, isDirectory: true))
    } else {
        try await stopRunningCopies()
        app = source
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = false
    let instance: NSRunningApplication = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    guard instance.bundleURL?.resolvingSymlinksInPath().path == app.resolvingSymlinksInPath().path else {
        throw LaunchError("macOS opened a different copy of Poof.")
    }
    print("Launched \(app.path) (PID \(instance.processIdentifier))")
} catch {
    FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
