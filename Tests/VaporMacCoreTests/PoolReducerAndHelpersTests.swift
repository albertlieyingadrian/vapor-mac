import Foundation
import XCTest
@testable import VaporMacCore

final class PoolReducerAndHelpersTests: XCTestCase {
    // MARK: - DaemonEndpoint

    func testDaemonEndpointHTTPAndWSLoopback() {
        let http = DaemonEndpoint.parse("http://127.0.0.1:7780")
        XCTAssertNotNil(http)
        XCTAssertTrue(http!.isLocalLoopback)
        XCTAssertEqual(http!.httpBaseURL?.absoluteString, "http://127.0.0.1:7780")
        XCTAssertEqual(http!.wsEventsURL?.absoluteString, "ws://127.0.0.1:7780/v1/events")
        XCTAssertNil(http!.unixSocketPath)

        let ws = DaemonEndpoint.parse("ws://localhost:7780")
        XCTAssertNotNil(ws)
        XCTAssertTrue(ws!.isLocalLoopback)
        XCTAssertEqual(ws!.httpBaseURL?.absoluteString, "http://localhost:7780")
        XCTAssertEqual(ws!.wsEventsURL?.absoluteString, "ws://localhost:7780/v1/events")

        let ipv6 = DaemonEndpoint.parse("http://[::1]:7780")
        XCTAssertNotNil(ipv6)
        XCTAssertTrue(ipv6!.isLocalLoopback)

        let remote = DaemonEndpoint.parse("https://vapor.internal:8443")
        XCTAssertNotNil(remote)
        XCTAssertFalse(remote!.isLocalLoopback)
        XCTAssertEqual(remote!.httpBaseURL?.absoluteString, "https://vapor.internal:8443")
        XCTAssertEqual(remote!.wsEventsURL?.absoluteString, "wss://vapor.internal:8443/v1/events")
    }

    func testDaemonEndpointUnixSocketAndInvalid() {
        let unix = DaemonEndpoint.parse("unix:///tmp/vapord.sock")
        XCTAssertNotNil(unix)
        XCTAssertTrue(unix!.isLocalLoopback)
        XCTAssertEqual(unix!.unixSocketPath, "/tmp/vapord.sock")
        XCTAssertNil(unix!.httpBaseURL)
        XCTAssertNil(unix!.wsEventsURL)

        XCTAssertNil(DaemonEndpoint.parse(""))
        XCTAssertNil(DaemonEndpoint.parse("   "))
        XCTAssertNil(DaemonEndpoint.parse("ftp://127.0.0.1:7780"))
        XCTAssertNil(DaemonEndpoint.parse("unix://relative/path"))
        XCTAssertNil(DaemonEndpoint.parse("unix:///"))
    }

    // MARK: - ReconnectBackoff

    func testReconnectBackoffBounds() {
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: -5), 1.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 0), 1.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 1), 1.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 2), 2.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 3), 4.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 4), 8.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 5), 16.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 6), 30.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: 100), 30.0)
        XCTAssertEqual(ReconnectBackoff.delay(forAttempt: Int.max), 30.0)
    }

    // MARK: - PoolReducer & NotificationPolicy

    func testReducerDoesNotNotifyBeforeInitialSnapshotOrOnSnapshot() {
        var state = PoolState()
        XCTAssertEqual(state.statusBadge, .offline)

        PoolReducer.markConnected(state: &state)
        XCTAssertFalse(state.hasInitialSnapshot)

        // Events arriving before initial snapshot must NOT emit notifications.
        let preSnapshotIntents = PoolReducer.reduce(
            state: &state,
            event: .limitHit(sessionId: "s1", accountId: "claude:work", provider: .claude, reason: "5h"),
            nowSecs: 100
        )
        XCTAssertTrue(preSnapshotIntents.isEmpty)

        // Initial snapshot itself must NOT emit notifications, even with limited / reset-eligible accounts.
        let limitedAccount = AccountRecord(
            id: "claude:work",
            label: "work@example.com",
            provider: .claude,
            readiness: .limited(resetsAtSecs: 500, reason: "5h limit"),
            usage: UsageSnapshot(observedAtSecs: 100, earnedResetAvailable: true)
        )
        let snapshotIntents = PoolReducer.reduce(
            state: &state,
            event: .snapshot(PoolSnapshot(generatedAtSecs: 100, accounts: [limitedAccount])),
            nowSecs: 100
        )
        XCTAssertTrue(snapshotIntents.isEmpty)
        XCTAssertTrue(state.hasInitialSnapshot)
        XCTAssertEqual(state.statusBadge, .attention)
    }

    func testReducerNotificationCooldownsAndDeterministicIdentifiers() {
        var state = PoolState()
        let work = AccountRecord(id: "claude:work", label: "work@example.com", provider: .claude, readiness: .ready)
        let team = AccountRecord(id: "codex:team", label: "team@example.com", provider: .codex, readiness: .ready)

        _ = PoolReducer.reduce(
            state: &state,
            event: .snapshot(PoolSnapshot(generatedAtSecs: 1_000, accounts: [work, team])),
            nowSecs: 1_000
        )
        XCTAssertEqual(state.statusBadge, .healthy)

        // Limit hit: emits with deterministic identifier, then suppressed for 60s
        let limit1 = PoolReducer.reduce(
            state: &state,
            event: .limitHit(sessionId: "s1", accountId: "claude:work", provider: .claude, reason: "5h reached"),
            nowSecs: 1_010
        )
        XCTAssertEqual(limit1.count, 1)
        XCTAssertEqual(limit1[0].identifier, "limit_hit:claude:work")
        XCTAssertEqual(limit1[0].category, NotificationPolicy.limitHitCategory)
        XCTAssertEqual(state.statusBadge, .attention)

        let limit2 = PoolReducer.reduce(
            state: &state,
            event: .limitHit(sessionId: "s2", accountId: "claude:work", provider: .claude, reason: "5h reached"),
            nowSecs: 1_069
        )
        XCTAssertTrue(limit2.isEmpty)

        let limit3 = PoolReducer.reduce(
            state: &state,
            event: .limitHit(sessionId: "s3", accountId: "claude:work", provider: .claude, reason: "5h reached"),
            nowSecs: 1_070
        )
        XCTAssertEqual(limit3.count, 1)

        // Reset eligible: 300s cooldown
        let reset1 = PoolReducer.reduce(
            state: &state,
            event: .resetEligible(accountId: "claude:work", provider: .claude, claimUrl: nil),
            nowSecs: 1_100
        )
        XCTAssertEqual(reset1.count, 1)
        XCTAssertEqual(reset1[0].identifier, "reset_eligible:claude:work")
        XCTAssertEqual(reset1[0].category, NotificationPolicy.resetEligibleCategory)

        let reset2 = PoolReducer.reduce(
            state: &state,
            event: .resetEligible(accountId: "claude:work", provider: .claude, claimUrl: nil),
            nowSecs: 1_399
        )
        XCTAssertTrue(reset2.isEmpty)

        let reset3 = PoolReducer.reduce(
            state: &state,
            event: .resetEligible(accountId: "claude:work", provider: .claude, claimUrl: nil),
            nowSecs: 1_400
        )
        XCTAssertEqual(reset3.count, 1)

        // Handoff committed: deduped by session_id:swap_epoch AND 5s cooldown per account
        let receipt1 = HandoffReceipt(
            sessionId: "sess-1",
            swapEpoch: 1,
            fromAccount: "claude:work",
            toAccount: "codex:team",
            toProvider: .codex,
            committedAtSecs: 1_500
        )
        let handoff1 = PoolReducer.reduce(state: &state, event: .handoffCommitted(receipt1), nowSecs: 1_500)
        XCTAssertEqual(handoff1.count, 1)
        XCTAssertEqual(handoff1[0].identifier, "handoff:sess-1:1")

        // Exact duplicate never notifies again even well after 5s
        let handoffDup = PoolReducer.reduce(state: &state, event: .handoffCommitted(receipt1), nowSecs: 2_000)
        XCTAssertTrue(handoffDup.isEmpty)

        // Distinct handoff to same target account within 5s is suppressed
        let receipt2 = HandoffReceipt(
            sessionId: "sess-2",
            swapEpoch: 1,
            fromAccount: "claude:work",
            toAccount: "codex:team",
            toProvider: .codex,
            committedAtSecs: 1_503
        )
        let handoffTooSoon = PoolReducer.reduce(state: &state, event: .handoffCommitted(receipt2), nowSecs: 1_503)
        XCTAssertTrue(handoffTooSoon.isEmpty)

        let receipt3 = HandoffReceipt(
            sessionId: "sess-3",
            swapEpoch: 1,
            fromAccount: "claude:work",
            toAccount: "codex:team",
            toProvider: .codex,
            committedAtSecs: 1_505
        )
        let handoffAfterCooldown = PoolReducer.reduce(state: &state, event: .handoffCommitted(receipt3), nowSecs: 1_505)
        XCTAssertEqual(handoffAfterCooldown.count, 1)
        XCTAssertEqual(handoffAfterCooldown[0].identifier, "handoff:sess-3:1")
    }

    func testReducerUpdatesLeasesAccountsAndUsage() {
        var state = PoolState()
        let acc = AccountRecord(id: "claude:work", label: "work", provider: .claude, readiness: .ready)
        _ = PoolReducer.reduce(state: &state, event: .snapshot(PoolSnapshot(generatedAtSecs: 10, accounts: [acc])), nowSecs: 10)

        let lease = Lease(
            token: 42,
            sessionId: "s1",
            hostId: "mac",
            accountId: "claude:work",
            provider: .claude,
            tier: .frontier,
            acquiredAtSecs: 10,
            expiresAtSecs: 310
        )
        _ = PoolReducer.reduce(state: &state, event: .leaseAcquired(lease), nowSecs: 11)
        XCTAssertEqual(state.leases.count, 1)

        let usage = UsageSnapshot(
            observedAtSecs: 12,
            fiveHour: QuotaWindow(used: 4_500, resetsAtSecs: 18_000, windowSecs: 18_000)
        )
        _ = PoolReducer.reduce(state: &state, event: .usageObserved(accountId: "claude:work", provider: .claude, usage: usage), nowSecs: 12)
        XCTAssertEqual(state.accounts.first?.usage?.fiveHour?.used, 4_500)

        _ = PoolReducer.reduce(state: &state, event: .leaseReleased(token: 42, sessionId: "s1"), nowSecs: 13)
        XCTAssertTrue(state.leases.isEmpty)
    }

    // MARK: - AccountSlug

    func testAccountSlugSanitizationCollisionAndTraversalSafety() {
        XCTAssertEqual(AccountSlug.slugify("Work@Example.COM"), "work-example-com")
        XCTAssertEqual(AccountSlug.slugify("  ../../etc/passwd  "), "etc-passwd")
        XCTAssertEqual(AccountSlug.slugify("///...///"), "account")
        XCTAssertEqual(AccountSlug.slugify(""), "account")

        let longLabel = String(repeating: "a", count: 50)
        let slug1 = AccountSlug.slugify(longLabel)
        XCTAssertEqual(slug1.count, 32)

        let slug2 = AccountSlug.slugify(longLabel, existingIds: [slug1])
        XCTAssertLessThanOrEqual(slug2.count, 32)
        XCTAssertTrue(slug2.hasSuffix("-2"))
        XCTAssertNotEqual(slug1, slug2)

        let deduped = AccountSlug.slugify("work", existingIds: ["work", "work-2"])
        XCTAssertEqual(deduped, "work-3")
    }

    // MARK: - ProfileLoginPlan

    func testProfileLoginPlanClaudeCodexAndAntigravityRejection() throws {
        let claudePlan = try ProfileLoginPlan.build(
            provider: .claude,
            label: "work@example.com",
            homeDirectory: "/Users/dev",
            existingIds: ["claude:work-example-com"]
        )
        XCTAssertEqual(claudePlan.slug, "work-example-com-2")
        XCTAssertEqual(claudePlan.accountId, "claude:work-example-com-2")
        XCTAssertEqual(claudePlan.profileDir, "/Users/dev/.config/vapor/profiles/claude/work-example-com-2")
        XCTAssertEqual(claudePlan.envVarName, "CLAUDE_CONFIG_DIR")
        XCTAssertTrue(claudePlan.scriptContents.hasPrefix("#!/bin/zsh -l\n"))
        XCTAssertTrue(claudePlan.scriptContents.contains("trap 'rm -f \"$0\"' EXIT"))
        XCTAssertTrue(claudePlan.scriptContents.contains("export CLAUDE_CONFIG_DIR='/Users/dev/.config/vapor/profiles/claude/work-example-com-2'"))
        XCTAssertTrue(claudePlan.scriptContents.contains("claude login"))

        let codexPlan = try ProfileLoginPlan.build(
            provider: .codex,
            label: "team",
            homeDirectory: "/Users/dev"
        )
        XCTAssertEqual(codexPlan.envVarName, "CODEX_HOME")
        XCTAssertEqual(codexPlan.profileDir, "/Users/dev/.config/vapor/profiles/codex/team")
        XCTAssertTrue(codexPlan.scriptContents.contains("export CODEX_HOME='/Users/dev/.config/vapor/profiles/codex/team'"))
        XCTAssertTrue(codexPlan.scriptContents.contains("codex login"))

        XCTAssertThrowsError(
            try ProfileLoginPlan.build(provider: .antigravity, label: "local", homeDirectory: "/Users/dev")
        ) { error in
            XCTAssertEqual(error as? ProfileLoginError, .unsupportedProvider(.antigravity))
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }

    // MARK: - LocalDaemonDiscovery & DurationFormatter

    func testLocalDaemonDiscovery() {
        let candidates = LocalDaemonDiscovery.candidatePaths(homeDirectory: "/Users/dev")
        XCTAssertEqual(candidates, [
            "/Users/dev/.local/bin/vapord",
            "/opt/homebrew/bin/vapord",
            "/usr/local/bin/vapord",
        ])

        let found = LocalDaemonDiscovery.findExecutable(homeDirectory: "/Users/dev") { path in
            path == "/opt/homebrew/bin/vapord"
        }
        XCTAssertEqual(found, "/opt/homebrew/bin/vapord")

        XCTAssertTrue(LocalDaemonDiscovery.isTranslocatedOrDMG(bundlePath: "/Volumes/Vapor/Vapor.app"))
        XCTAssertTrue(LocalDaemonDiscovery.isTranslocatedOrDMG(
            bundlePath: "/private/var/folders/ab/cd/T/AppTranslocation/1234/d/Vapor.app"
        ))
        XCTAssertFalse(LocalDaemonDiscovery.isTranslocatedOrDMG(bundlePath: "/Applications/Vapor.app"))
    }

    func testDurationFormatter() {
        XCTAssertEqual(DurationFormatter.formatResetCountdown(resetsAtSecs: 100, nowSecs: 100), "now")
        XCTAssertEqual(DurationFormatter.formatResetCountdown(resetsAtSecs: 90, nowSecs: 100), "now")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 0), "now")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 45), "<1m")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 45 * 60), "45m")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 2 * 3600), "2h")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 2 * 3600 + 14 * 60), "2h 14m")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 24 * 3600), "1d")
        XCTAssertEqual(DurationFormatter.formatRemaining(seconds: 2 * 86400 + 5 * 3600), "2d 5h")
    }
}
