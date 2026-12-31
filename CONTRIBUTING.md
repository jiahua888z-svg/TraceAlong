# Contributing

Focus on restoring the right files, accurate handoffs and clear user control. Use synthetic data in every reproduction. Remove secrets, screenshots of private desktops and original user paths.

1. Start with a small issue and explain the real task it would improve. Include OS version and architecture, sample inputs, expected and actual outcomes. Use [SECURITY.md](SECURITY.md) for private reports.
2. Build locally with `./build.sh`. Tests require a macOS desktop session, Swift, Apple Command Line Tools and Python 3. Use `./scripts/test.sh`. No global package installation is required.
3. Test at least one normal and one failure case. Changes to storage require a rollback scenario. Changes to agent tools require cross-entry visibility, stale revision and revocation tests.
4. Keep source, local data and release archives separate. Do not commit a user library, private configuration, access keys or real work files.
5. State which platforms you actually tested. Keep the existing copyright and license notices. Submit only work you may share under this project's license.

## Where to look

- `install.sh` starts setup. `src/ClientSetup.swift` handles reversible, reviewed settings. `src/AgentSpace.swift` tracks persistent identities and task matching, and `src/LibrarySearch.swift` reads bounded excerpts from approved directories.
- `src/main.swift` owns the native window, native pickers, the page bridge and periodic checks. Native file choices stay out of page-controlled paths.
- `src/Store.swift` owns transactions. `Delivery.swift` handles review and recovery, `Protection.swift` handles watches and `Transfer.swift` handles export and migration.
- `src/Sharing.swift` and `src/Coordination.swift` implement capability checks and advisory assignments. `mcp/main.swift` speaks JSON-RPC over stdio.
- `web/trace.js` draws the first-screen path. `web/app.js` routes views. `web/files.js` handles review and `web/workspace.js` exposes project controls. UI scripts are local and use no remote fonts.
- `tests` contains synthetic storage, exercise, protocol, interop and WKWebView tests. `scripts/version.sh` is the packaging list for runtime components.

Please use “agent” in interface copy. Keep the Chinese name 轨迹 and the product spelling TraceAlong.
