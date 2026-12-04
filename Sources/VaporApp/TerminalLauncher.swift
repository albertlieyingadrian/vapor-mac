import AppKit
import Foundation
import VaporMacCore

/// Launches isolated provider login flows in Terminal.app via self-deleting `.command` files.
/// Uses zero AppleScript and triggers zero Automation/TCC prompts.
enum TerminalLauncher {
    static func launch(plan: ProfileLoginPlan) throws {
        let fm = FileManager.default
        let dirURL = URL(fileURLWithPath: plan.profileDir, isDirectory: true)
        try fm.createDirectory(
            at: dirURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: plan.profileDir)

        let scriptName = "vapor-login-\(plan.provider.rawValue)-\(plan.slug)-\(UUID().uuidString.prefix(8)).command"
        let scriptURL = fm.temporaryDirectory.appendingPathComponent(scriptName)
        guard let data = plan.scriptContents.data(using: .utf8) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try data.write(to: scriptURL, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        guard NSWorkspace.shared.open(scriptURL) else {
            throw NSError(
                domain: "TerminalLauncher",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "Failed to open login script in Terminal (\(scriptURL.lastPathComponent))."
                ]
            )
        }
    }
}
