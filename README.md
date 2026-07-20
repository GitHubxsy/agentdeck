# AgentDeck

AgentDeck is an iOS 17+ SwiftUI controller inspired by the interaction model of Codex Micro. It turns multi-agent coding work into a tactile mobile dashboard without copying the product's branding or hardware design.

## Included

- Live agent cards for idle, thinking, complete, needs-input, and error states.
- Accept, reject, voice prompt, and new-agent command keys.
- A reasoning-depth dial with Quick, Balanced, Deep, and Maximum modes.
- A four-action skill pad for Explain, Test, Document, and Refactor.
- Six programmable deck layers.
- Agent detail and activity screens.
- Real on-device speech recognition for voice prompts.
- App Shortcuts for opening the deck and preparing a new coding task.
- Haptic feedback for tactile controls.
- A real authenticated Mac Bridge backed by the locally logged-in Codex app-server.

## Codex Bridge

AgentDeck uses `CodexBridgeClient` by default. The Mac Bridge spawns
`codex app-server --stdio`, creates real Codex threads and turns, streams their
state into the controller, and forwards command or file approvals.

The Bridge reuses the local Codex login. ChatGPT credentials are never copied to
the iOS app.

For Simulator development, run this from the repository root:

```bash
codex login status
node bridge/agentdeck-bridge.mjs
```

Then open AgentDeck Settings and test the defaults:

- URL: `http://127.0.0.1:8765`
- Token: `agentdeck-local-dev`
- Workspace: empty, which uses the Bridge working directory

The development token is only suitable for the default loopback listener. See
[`bridge/README.md`](bridge/README.md) before connecting a physical iPhone.

## Run

1. Install Xcode and Codex CLI, then sign in with `codex login`.
2. Open `FocusFlow.xcodeproj` (the existing project container).
3. Start the Bridge with `node bridge/agentdeck-bridge.mjs`.
4. Select the `FocusFlow` scheme and an iOS 17+ simulator or device.
5. Build and run. Voice prompts require microphone and speech-recognition permission.

The bundle identifier is `com.example.AgentDeck`; change it before device signing or distribution.
