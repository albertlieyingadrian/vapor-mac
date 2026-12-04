import Foundation
import XCTest
@testable import VaporMacCore

final class WireContractTests: XCTestCase {
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    func testVaporMacVersionConstants() {
        XCTAssertEqual(VaporMacVersion.current, "0.1.0")
        XCTAssertEqual(VaporMacVersion.buildNumber, "1")
        XCTAssertEqual(
            VaporMacVersion.sparklePublicKey,
            "q3Sn8WkrC5wZWxnaTYiCt/EMw2ioJXjHJ+vm21jgf2Q="
        )
    }

    func testHealthResponseDecoding() throws {
        let json = """
        {
          "status": "ok",
          "version": "0.1.0"
        }
        """
        let resp = try decoder.decode(HealthResponse.self, from: Data(json.utf8))
        XCTAssertEqual(resp, HealthResponse(status: "ok", version: "0.1.0"))
    }

    func testAccountReadinessAllFourVariantsAndForwardCompat() throws {
        let ready = try decoder.decode(AccountReadiness.self, from: Data("\"ready\"".utf8))
        XCTAssertEqual(ready, .ready)
        XCTAssertTrue(ready.isReady)
        XCTAssertFalse(ready.needsAttention)

        let signedOut = try decoder.decode(AccountReadiness.self, from: Data("\"signed_out\"".utf8))
        XCTAssertEqual(signedOut, .signedOut)
        XCTAssertTrue(signedOut.isSignedOut)
        XCTAssertTrue(signedOut.needsAttention)

        let limitedJson = """
        {
          "limited": {
            "resets_at_secs": 1765010000,
            "reason": "5h rate limit reached"
          }
        }
        """
        let limited = try decoder.decode(AccountReadiness.self, from: Data(limitedJson.utf8))
        XCTAssertEqual(limited, .limited(resetsAtSecs: 1765010000, reason: "5h rate limit reached"))
        XCTAssertTrue(limited.isLimited)
        XCTAssertTrue(limited.needsAttention)

        let limitedNullResetJson = """
        {
          "limited": {
            "resets_at_secs": null,
            "reason": "quota exhausted"
          }
        }
        """
        let limitedNull = try decoder.decode(AccountReadiness.self, from: Data(limitedNullResetJson.utf8))
        XCTAssertEqual(limitedNull, .limited(resetsAtSecs: nil, reason: "quota exhausted"))

        let heldJson = """
        {
          "held": {
            "reason": "held by operator"
          }
        }
        """
        let held = try decoder.decode(AccountReadiness.self, from: Data(heldJson.utf8))
        XCTAssertEqual(held, .held(reason: "held by operator"))
        XCTAssertTrue(held.isHeld)
        XCTAssertFalse(held.needsAttention)

        // Forward compatibility: unknown string tag and unknown object tag
        let unknownStr = try decoder.decode(AccountReadiness.self, from: Data("\"draining\"".utf8))
        XCTAssertEqual(unknownStr, .unknown("draining"))

        let unknownObj = try decoder.decode(
            AccountReadiness.self,
            from: Data("{\"cooldown\":{\"secs\":30}}".utf8)
        )
        XCTAssertEqual(unknownObj, .unknown("cooldown"))

        // Round-trip encode/decode for all known variants
        for variant in [ready, signedOut, limited, held] {
            let encoded = try encoder.encode(variant)
            let redecoded = try decoder.decode(AccountReadiness.self, from: encoded)
            XCTAssertEqual(redecoded, variant)
        }
    }

    func testProviderKindAndModelTierForwardCompatibility() throws {
        XCTAssertEqual(try decoder.decode(ProviderKind.self, from: Data("\"claude\"".utf8)), .claude)
        XCTAssertEqual(try decoder.decode(ProviderKind.self, from: Data("\"codex\"".utf8)), .codex)
        XCTAssertEqual(try decoder.decode(ProviderKind.self, from: Data("\"antigravity\"".utf8)), .antigravity)
        XCTAssertEqual(try decoder.decode(ProviderKind.self, from: Data("\"gemini_next\"".utf8)), .unknown("gemini_next"))

        XCTAssertEqual(try decoder.decode(ModelTier.self, from: Data("\"frontier\"".utf8)), .frontier)
        XCTAssertEqual(try decoder.decode(ModelTier.self, from: Data("\"standard\"".utf8)), .standard)
        XCTAssertEqual(try decoder.decode(ModelTier.self, from: Data("\"hydrogen\"".utf8)), .hydrogen)
        XCTAssertEqual(try decoder.decode(ModelTier.self, from: Data("\"ultra\"".utf8)), .unknown("ultra"))
    }

    func testPoolSnapshotAndQuotaWindowPercentUsed() throws {
        let json = """
        {
          "generated_at_secs": 1765000120,
          "accounts": [
            {
              "id": "claude:work",
              "label": "work@example.com",
              "provider": "claude",
              "pinned_host": null,
              "config_dir": "/Users/dev/.config/vapor/profiles/claude/work",
              "readiness": "ready",
              "usage": {
                "observed_at_secs": 1765000100,
                "five_hour": {
                  "used": 3250,
                  "resets_at_secs": 1765014400,
                  "window_secs": 18000
                },
                "weekly": {
                  "used": 5400,
                  "resets_at_secs": 1765500000,
                  "window_secs": 604800
                },
                "groups": [
                  {
                    "name": "claude-opus",
                    "models": ["claude-opus-4-6", "claude-sonnet-4-6"],
                    "five_hour": {
                      "used": 2500,
                      "resets_at_secs": 1765014400,
                      "window_secs": 18000
                    },
                    "weekly": {
                      "used": 4000,
                      "resets_at_secs": 1765500000,
                      "window_secs": 604800
                    }
                  }
                ],
                "earned_reset_available": true
              },
              "active_sessions": 1,
              "active_frontier_sessions": 1,
              "supports_images": true
            }
          ],
          "leases": [
            {
              "token": 7,
              "session_id": "sess-01",
              "host_id": "macbook-pro",
              "account_id": "claude:work",
              "provider": "claude",
              "tier": "frontier",
              "acquired_at_secs": 1765000000,
              "expires_at_secs": 1765000300
            }
          ],
          "metadata": {
            "daemon": "vapord"
          }
        }
        """

        let snapshot = try decoder.decode(PoolSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(snapshot.generatedAtSecs, 1765000120)
        XCTAssertEqual(snapshot.accounts.count, 1)
        XCTAssertEqual(snapshot.leases.count, 1)
        XCTAssertEqual(snapshot.metadata["daemon"], "vapord")

        let account = snapshot.accounts[0]
        XCTAssertEqual(account.id, "claude:work")
        XCTAssertEqual(account.usage?.fiveHour?.used, 3250)
        XCTAssertEqual(account.usage?.fiveHour?.percentUsed ?? -1, 32.5, accuracy: 0.0001)
        XCTAssertEqual(account.usage?.weekly?.percentUsed ?? -1, 54.0, accuracy: 0.0001)
        XCTAssertEqual(account.usage?.groups.first?.name, "claude-opus")
        XCTAssertEqual(account.usage?.earnedResetAvailable, true)
    }

    func testClaimResetImportAndDeleteResponses() throws {
        let claimJson = """
        {
          "account_id": "codex:team",
          "provider": "codex",
          "status": "restored",
          "reason": "redeemed earned reset credit",
          "claim_url": null,
          "source": "native:codex"
        }
        """
        let claim = try decoder.decode(ClaimResetResponse.self, from: Data(claimJson.utf8))
        XCTAssertEqual(claim.accountId, "codex:team")
        XCTAssertEqual(claim.provider, .codex)
        XCTAssertEqual(claim.status, "restored")
        XCTAssertEqual(claim.reason, "redeemed earned reset credit")
        XCTAssertNil(claim.claimUrl)
        XCTAssertEqual(claim.source, "native:codex")

        let importJson = """
        {
          "imported": [
            {
              "id": "claude:work",
              "label": "work@example.com",
              "provider": "claude",
              "pinned_host": null,
              "config_dir": "/Users/dev/.claude",
              "readiness": "ready",
              "usage": null,
              "active_sessions": 0,
              "active_frontier_sessions": 0,
              "supports_images": true
            }
          ],
          "skipped": ["claude:personal"]
        }
        """
        let imported = try decoder.decode(ImportAccountsResponse.self, from: Data(importJson.utf8))
        XCTAssertEqual(imported.imported.count, 1)
        XCTAssertEqual(imported.skipped, ["claude:personal"])

        let deleteJson = """
        {
          "removed": true,
          "revoked_leases": 2
        }
        """
        let deleted = try decoder.decode(DeleteAccountResponse.self, from: Data(deleteJson.utf8))
        XCTAssertEqual(deleted, DeleteAccountResponse(removed: true, revokedLeases: 2))
    }

    func testAllPoolEventVariantsDecodeAndRoundTrip() throws {
        let payloads: [(String, (PoolEvent) -> Bool)] = [
            (
                """
                {
                  "type": "snapshot",
                  "generated_at_secs": 1765000120,
                  "accounts": [],
                  "leases": [],
                  "metadata": {"daemon": "vapord"}
                }
                """,
                { if case .snapshot(let s) = $0 { return s.generatedAtSecs == 1765000120 } else { return false } }
            ),
            (
                """
                {
                  "type": "lease_acquired",
                  "token": 7,
                  "session_id": "sess-01",
                  "host_id": "macbook-pro",
                  "account_id": "claude:work",
                  "provider": "claude",
                  "tier": "frontier",
                  "acquired_at_secs": 1765000000,
                  "expires_at_secs": 1765000300
                }
                """,
                { if case .leaseAcquired(let l) = $0 { return l.token == 7 && l.tier == .frontier } else { return false } }
            ),
            (
                """
                {
                  "type": "lease_released",
                  "token": 7,
                  "session_id": "sess-01"
                }
                """,
                { if case .leaseReleased(let token, let sid) = $0 { return token == 7 && sid == "sess-01" } else { return false } }
            ),
            (
                """
                {
                  "type": "account_updated",
                  "id": "claude:personal",
                  "label": "personal@example.com",
                  "provider": "claude",
                  "pinned_host": null,
                  "config_dir": "/Users/dev/.claude",
                  "readiness": {"held": {"reason": "held by operator"}},
                  "usage": null,
                  "active_sessions": 0,
                  "active_frontier_sessions": 0,
                  "supports_images": true
                }
                """,
                { if case .accountUpdated(let a) = $0 { return a.id == "claude:personal" && a.readiness == .held(reason: "held by operator") } else { return false } }
            ),
            (
                """
                {
                  "type": "usage_observed",
                  "account_id": "claude:work",
                  "provider": "claude",
                  "usage": {
                    "observed_at_secs": 1765000100,
                    "five_hour": {"used": 3250, "resets_at_secs": 1765014400, "window_secs": 18000},
                    "weekly": null,
                    "groups": [],
                    "earned_reset_available": false
                  }
                }
                """,
                { if case .usageObserved(let id, let p, let u) = $0 { return id == "claude:work" && p == .claude && u.fiveHour?.used == 3250 } else { return false } }
            ),
            (
                """
                {
                  "type": "session_started",
                  "session_id": "sess-01",
                  "account_id": "claude:work",
                  "provider": "claude",
                  "cwd": "/Users/dev/src/vapor",
                  "started_at_secs": 1765000000
                }
                """,
                { if case .sessionStarted(let sid, let aid, let p, let cwd, let ts) = $0 { return sid == "sess-01" && aid == "claude:work" && p == .claude && cwd == "/Users/dev/src/vapor" && ts == 1765000000 } else { return false } }
            ),
            (
                """
                {
                  "type": "session_ended",
                  "session_id": "sess-01",
                  "account_id": "claude:work",
                  "provider": "claude",
                  "cwd": "/Users/dev/src/vapor",
                  "exit_code": 0,
                  "transcript_path": "/Users/dev/.claude/projects/vapor/sess-01.jsonl",
                  "duration_secs": 120
                }
                """,
                { if case .sessionEnded(let sid, _, _, _, let code, let path, let dur) = $0 { return sid == "sess-01" && code == 0 && path != nil && dur == 120 } else { return false } }
            ),
            (
                """
                {
                  "type": "limit_hit",
                  "session_id": "sess-01",
                  "account_id": "codex:team",
                  "provider": "codex",
                  "reason": "5h rate limit reached"
                }
                """,
                { if case .limitHit(let sid, let aid, let p, let r) = $0 { return sid == "sess-01" && aid == "codex:team" && p == .codex && r == "5h rate limit reached" } else { return false } }
            ),
            (
                """
                {
                  "type": "handoff_committed",
                  "session_id": "sess-01",
                  "swap_epoch": 1,
                  "from_account": "codex:team",
                  "to_account": "claude:work",
                  "to_provider": "claude",
                  "committed_at_secs": 1765000115
                }
                """,
                { if case .handoffCommitted(let r) = $0 { return r.sessionId == "sess-01" && r.swapEpoch == 1 && r.fromAccount == "codex:team" && r.toAccount == "claude:work" } else { return false } }
            ),
            (
                """
                {
                  "type": "reset_eligible",
                  "account_id": "claude:work",
                  "provider": "claude",
                  "claim_url": "https://claude.ai/settings/usage"
                }
                """,
                { if case .resetEligible(let aid, let p, let url) = $0 { return aid == "claude:work" && p == .claude && url == "https://claude.ai/settings/usage" } else { return false } }
            ),
            (
                """
                {
                  "type": "future_plugin_event_v2",
                  "arbitrary_payload": {"nested": [1, 2, 3]}
                }
                """,
                { if case .unknown(let name) = $0 { return name == "future_plugin_event_v2" } else { return false } }
            ),
        ]

        for (index, (json, check)) in payloads.enumerated() {
            let decoded = try decoder.decode(PoolEvent.self, from: Data(json.utf8))
            XCTAssertTrue(check(decoded), "Variant at index \(index) failed check: \(decoded)")

            let reencoded = try encoder.encode(decoded)
            let roundTripped = try decoder.decode(PoolEvent.self, from: reencoded)
            XCTAssertEqual(roundTripped, decoded, "Round-trip mismatch at index \(index)")
        }
    }
}
