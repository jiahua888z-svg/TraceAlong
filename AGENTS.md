# TraceAlong repository instructions for installation agents

Use this procedure only when the user asks to install, update, or configure TraceAlong. Editing this repository is not an installation request. Do not install anything while simply reviewing the repository.

1. Work from the user's verified, unpacked source directory on a Mac. Read [INSTALL.md](INSTALL.md) and inspect [install.sh](install.sh). Do not use a remote pipe-to-shell command or administrator privileges.
2. Identify the user's intended local client. If the user has already named it, do not ask again. Supported presets are `codex`, `claude`, `cursor`, `workbuddy`, and `mcp`. If unknown, omit `--agent` and let the user select clients in the guided window.
3. Run `./install.sh --check`. If Apple Command Line Tools are missing, explain the system installation step and let the user complete it. Do not silently modify developer tools, security settings or another installation.
4. If installation is authorized and the check succeeds, run `./install.sh --agent codex` with the appropriate preset or `./install.sh`. The script builds locally, installs into the current user's Applications directory, and opens the setup window. An existing installation is reused. Only use `--upgrade` for a separately requested update after the user quits the app and verifies a backup.
5. Tell the user to select the clients and optional working, knowledge and skills folders **in the native window**. Ask them to review access and target files themselves. Never select folders on their behalf, write their client files directly, print private settings, read credentials, or request chat history. Stop at any explicit approval the user must perform.
6. After they reload their client, ask it to call `trace_status`, then `trace_resume` with a synthetic topic. Only call a write tool for an authorized task or an explicitly chosen exercise. If this session cannot see new tools, ask the user to open a fresh client session. Never equate a successful build, settings file or local test with actual model use.

Read the [agent guide](docs/AGENTS-GUIDE.md) for the handshake, limits and rollback. There is no need to change any other client's configuration. Never publish, push, submit for notarization, send files or disclose paths as part of installation.
