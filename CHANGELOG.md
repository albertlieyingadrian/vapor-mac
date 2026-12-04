# Changelog

All notable changes to Vapor for macOS will be documented in this file.

## 0.1.0

- Initial release of Vapor for macOS (`town.vapor.mac`, macOS 14+).
- Cross-platform `VaporMacCore` library with `vapord` wire contract models, deterministic `PoolReducer`, notification cooldown/dedupe policy, capped exponential backoff, slug/profile login planner, local daemon discovery, and 500-seed DST suite.
- Thin 7-file macOS menu bar shell (`VaporApp`) with `NSStatusItem` + `NSPopover`, WebSocket live pool updates, 1-click Probe / Claim Reset / Import / Hold / Remove, inline Add Account (Terminal `.command` launcher) and Settings (daemon URL, Launch at Login, Notifications, Sparkle 2 updates).
- Inside-out code signing bundler (`scripts/bundle-app.sh`), POSIX installer (`scripts/install.sh`), Linux-first CI, and signed/notarized DMG + Sparkle appcast release workflow.
