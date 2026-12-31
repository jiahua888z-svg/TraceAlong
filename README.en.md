# TraceAlong · 轨迹

**Switch agents without starting over.**

You updated a budget in Codex yesterday. Today you open Claude Code and ask it to pick up the proposal. TraceAlong lets the second agent find the revised quote, the reason for the change and the two documents still waiting for an update.

TraceAlong is a local-first memory app for AI agents on the same Mac. You decide which clients can share progress. Text-only handoffs work without selecting any folders.

macOS 13+ · Chinese interface · MCP and local skills · MIT · 1.0.0-rc.2 · Source only

[中文](README.md) · [Install](INSTALL.md) · [Access and revocation](docs/AGENTS-GUIDE.md) · [Privacy](PRIVACY.md)

![One ink stroke follows the handoff between agents and the user](docs/images/home.png)

### Ask a local agent to install it

Send the repository URL and this request to an agent that can run local commands on your Mac.

> Download tag v1.0.0-rc.2 into a new folder. Review AGENTS.md, INSTALL.md and the installer first. Check prerequisites, build TraceAlong and open the setup wizard for this client. Let me choose directories and confirm changes in the native window. Do not read credentials or modify other clients.

Or run these commands from trusted source on macOS 13 or later with Apple Command Line Tools and the macOS SDK installed.

```sh
./install.sh --check
./install.sh
```

Optionally use `./install.sh --agent codex` to preselect a client. Other presets are `claude`, `cursor`, `workbuddy` and `mcp`. Preselection does not grant access. The installer targets `~/Applications/TraceAlong.app`, uses local compilation and ad hoc signing, and does not edit your existing client settings. It does not require a cloud account. This release ships source code only. There is no prebuilt Mac download.

### Three choices at first use

1. **选择 agent** — choose your clients. Each has a separate local identity.
2. **选择目录** — optionally select the output, knowledge and skill directories. All three may be skipped. Add a short preference if useful.
3. **核对范围** — choose read, write or coordination access and whether to join future ordinary tasks. Verify the listed changes, then authorize them or use manual configuration.

![Select one or several clients](docs/images/agents.png)

Codex uses local MCP and a managed instruction block. Claude Code uses a skill and a local instruction block. Cursor and WorkBuddy have local skill presets. Other stdio clients can use an explicit configuration. Exact client behavior varies. The app does not intercept chats or force a model to call tools. Restart the client, ask for `trace_status`, then check for a real read and write receipt.

### Try it with two agents

Enable handoff for new work on both clients before starting. Give at least one client write access. Skip all three directory choices for a text-only test.

1. Ask the first agent to record a fictional event plan. The venue is available for three days and the freight quote is still pending.
2. Look for a write receipt. In the second client, ask what limited the event to three days and what still needs confirmation.
3. Check that the answer includes the venue constraint and the pending quote. If it cannot find the work, check that the client has loaded the skill or MCP tools. No chat history is imported.

Cross-client reads and writes have been tested with isolated profiles and MCP clients. Automatic tool use in everyday conversations depends on the client, model and permissions.

### Use it in your normal conversations

A client can resolve a short topic and period, start a new item if appropriate, load approved preferences and matching reference snippets, then checkpoint the result and next step. Another previously authorized client can pick it up later. Ambiguous matches, conflicting edits or stale dependencies are explicit. New connections do not inherit old work by default.

The local helper can run on demand with the desktop window closed. Optional managed outputs live in a separate per-task subfolder of your chosen work directory. Only explicitly submitted files are copied. Private history, grants and archived copies use `~/Library/Application Support/TraceAlongSpace`. The optional periodic file watcher requires the desktop app to be running. It is separate from on-demand handoff.

Other local processes under the same user may already have independent file access. A connected client may send authorized text or path information to its model. Keep secrets and personal information out of shared folders. [Storage and migration](docs/STORAGE.md).

### Explore or build without installing

- Run `python3 scripts/preview.py` and open `preview/TraceAlong.html` in a browser. Setup is simulated in this preview.
- Run `./build.sh` or `./build.sh --universal` for a standalone Mac build. Put the app in a stable location before connecting clients.
- Run `./scripts/test.sh` for isolated tests in a graphical macOS session.

[MIT](LICENSE) · [Notices](NOTICE.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
