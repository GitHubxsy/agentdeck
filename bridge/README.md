# AgentDeck Bridge

AgentDeck Bridge exposes a small authenticated HTTP API to the iOS app and
drives the locally authenticated `codex app-server` over its stdio JSONL
transport.

## Local Simulator

From the repository root:

```bash
node bridge/agentdeck-bridge.mjs
```

Defaults:

- URL: `http://127.0.0.1:8765`
- Token: `agentdeck-local-dev`
- Workspace: the directory where the bridge was started

The development token is only accepted by default because the server binds to
the loopback interface.

## Physical iPhone on a trusted LAN

Use a high-entropy token and bind explicitly:

```bash
AGENTDECK_BRIDGE_HOST=0.0.0.0 \
AGENTDECK_BRIDGE_TOKEN='<a-long-random-secret>' \
AGENTDECK_WORKSPACE='/absolute/path/to/project' \
node bridge/agentdeck-bridge.mjs
```

Enter the Mac's LAN URL and the same token in AgentDeck Settings. Do not expose
this development HTTP listener to the public internet. Put it behind TLS or an
SSH/VPN tunnel for connections outside a trusted local network.
