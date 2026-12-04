<p align="center">
  <a href="https://vapor.town">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://vapor.town/brand/vapor-mark-dark.svg" />
      <source media="(prefers-color-scheme: light)" srcset="https://vapor.town/brand/vapor-mark-light.svg" />
      <img alt="Vapor" src="https://vapor.town/brand/vapor-mark-dark.svg" width="72" height="72" />
    </picture>
  </a>
</p>

<h1 align="center">Vapor for macOS</h1>

A lightweight macOS menu bar companion for [`vapord`](https://github.com/hraness/vapor) — watch live AI coding account quotas, claim earned resets in one click, enroll isolated Claude & Codex profiles, and get notified on limit hits and session handoffs.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/vapor-mac-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/vapor-mac-light.svg">
  <img alt="Vapor for macOS architecture" src="docs/vapor-mac-light.svg" width="100%">
</picture>

## Install

Install the latest signed, notarized `Vapor.app` (macOS 14+):

```sh
curl -fsSL https://raw.githubusercontent.com/hraness/vapor-mac/main/scripts/install.sh | sh
```

Or install both `Vapor.app` and the `vapor` + `vapord` CLI/daemon:

```sh
curl -fsSL https://raw.githubusercontent.com/hraness/vapor-mac/main/scripts/install.sh | sh -s -- --with-vapor
```

You can also download the `.dmg` or `.zip` directly from [GitHub Releases](https://github.com/hraness/vapor-mac/releases/latest) and drag `Vapor.app` into `/Applications`. Automatic updates are delivered via Sparkle 2 with Ed25519 signature verification.

## Features

- **Live Menu Bar Status** — Monochrome Euler Spiral (`欧拉烟`) template icon reflecting `vapord` connectivity and pool health (offline, healthy, or attention needed).
- **Real-Time Quota & Lease Dashboard** — Connects to `vapord` over WebSocket (`/v1/events`) with capped exponential backoff (`1s…30s`), showing 5-hour and 7-day rolling quota bars, live reset countdowns (ticking only while the popover is open), active lease counts, and one-click **Probe**, **Claim Reset**, **Hold / Unhold**, and **Remove** (with active-lease conflict confirmation).
- **Zero-Prompt Isolated Profile Enrollment** — Add Claude (`CLAUDE_CONFIG_DIR`) or Codex (`CODEX_HOME`) accounts via self-deleting `.command` files opened in Terminal.app — zero AppleScript, zero TCC/Automation prompts, and no `.sheet()` dismissal when switching windows.
- **Smart macOS Notifications** — Cooldown-throttled, deduplicated alerts for limit hits, earned resets, and session handoffs, suppressed while the popover is already open. Clicking a notification opens the popover.
- **Local & Remote Daemons** — Connects to `http://127.0.0.1:7845` by default with one-click local daemon start, or point Settings at any remote `http://` / `https://` `vapord` endpoint.

## Architecture

Vapor for macOS is split into two SwiftPM targets:

- **`Sources/VaporMacCore/`** — Pure Foundation, cross-platform (`macOS` + `Linux`) wire models, deterministic `PoolReducer`, `NotificationPolicy`, `ReconnectBackoff`, `AccountSlug`, `ProfileLoginPlan`, `LocalDaemonDiscovery`, and `DurationFormatter`. Covered by unit tests and 500-seed deterministic simulation testing (DST).
- **`Sources/VaporApp/`** — Thin 7-file macOS AppKit + SwiftUI + Sparkle 2 shell (`AppDelegate`, `PoolStore`, `PoolView`, `AddAccountView`, `SettingsView`, `NotificationManager`, `TerminalLauncher`) with zero business logic.

## Linux-First CI

Because `VaporMacCore` has zero Apple-only imports, `VaporMacCoreTests` (including wire contract tests and 500-seed DST) run on `ubuntu-latest` (`swift:6.0-jammy`) on every push and pull request. The `macos-15` compile job runs only when a PR touches `Sources/VaporApp/**`, `Package.swift`, or `scripts/**` (and on `main`), keeping CI fast and cost-disciplined.

## Development

```sh
swift build
swift test
bash scripts/bundle-app.sh --out dist/Vapor.app
```

## License

[MIT](LICENSE)
