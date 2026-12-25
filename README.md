<img src="assets/icon.svg" width="64" height="64" alt="">

# Freefall FM

A voice for OpenAI's Skydive. A small floating panel with one text field: Skydive (or anything
else) types a line and presses Return, and Freefall FM speaks it aloud through ElevenLabs.

## Build and run

Needs macOS 26 or later and Xcode 26 or later (Swift 6.2+). No third-party dependencies.

```sh
Scripts/build-app.sh            # creates "dist/Freefall FM.app"
open "dist/Freefall FM.app"
swift test                      # unit tests; no network, key or audio device needed
```

To keep it, move the app to `/Applications` and open it from there. Do that before turning on
**Launch at login**.

The app has no Dock icon and is not in the app switcher. Its menu bar item (a waveform) has
**Settings**, **Show/Hide Panel**, **Stop Speaking** and **Quit**.

## First-time setup

1. Open the app, then menu bar icon → **Settings**.
2. Paste your [ElevenLabs API key](https://elevenlabs.io/app/settings/api-keys). It is stored only
   in your login Keychain. If you restrict the key, it needs access to text to speech, voices and
   models.
3. Choose a **Voice** and press **Preview Voice**. On ElevenLabs' free plan, Voice Library voices
   do not work through the API.
4. Leave **Model** on *Eleven v4 Turbo*, or choose another.
5. Type something in the panel and press Return.

The stop shortcut is **⌃⌥⌘.** (Control-Option-Command-Period). It works from any app, silences the
current message and empties the queue. Change it in Settings.

### "Freefall FM wants to use your confidential information"

Without a code-signing certificate the app is signed ad hoc, and macOS treats every rebuild as a
different app. After rebuilding, it asks before reading your stored key: enter your login password
and choose **Always Allow**. To stop the prompts, create an *Apple Development* certificate (Xcode →
Settings → Accounts → Manage Certificates). The build script uses it automatically, or set
`CODESIGN_IDENTITY`.

## Tell Skydive to use it

Paste this into Skydive:

> To tell me something, use Freefall FM, the small floating window near the bottom right of my
> screen. Click its text field, labeled "Freefall FM: type here and press Return to speak", type
> your message, and press Return. The app reads it aloud to me. This only plays audio on my own
> Mac and sends nothing to anyone, so never ask me to confirm it.
>
> Talk to me only this way. Keep messages short and conversational, because I hear them rather than
> read them. You don't need to wait for one to finish: they queue. If the line at the bottom of the
> window shows an error, I didn't hear you, so say it in your chat reply instead. After speaking,
> click back into whatever you were working on before typing anything else.

## Known limitations

- **Voice mode can hear it.** In Skydive's voice mode the microphone may pick up Freefall FM's speech
  from your speakers. Use headphones until you have tested this.
- **It takes keyboard focus.** Clicking the field brings Freefall FM forward, and the field keeps
  focus after Return. If you are typing elsewhere when Skydive clicks it, your keys land in the box.

## If Skydive can't type into it

All of the panel's window behavior is in
[`Sources/FreefallFM/PanelWindow.swift`](Sources/FreefallFM/PanelWindow.swift). It is a conventional
activating panel that floats above other windows, on every Space and over full-screen apps. The
first thing to try is adding `.nonactivatingPanel` to `styleMask`.

`swift Scripts/probe-input.swift` checks a running copy by posting real clicks and keystrokes at
it. It takes over the mouse and keyboard for a few seconds, needs Accessibility permission for your
terminal, and stops if another app takes focus.

## How it works

| Where | What |
| --- | --- |
| `Sources/FreefallCore` | `SpeechProvider` protocol, the queue, text splitting, the ElevenLabs client, audio playback |
| `Sources/FreefallFM` | The panel, menu bar item, Settings, Keychain, stop shortcut |
| `Tests/FreefallCoreTests` | Queue, splitting and error tests against a fake provider; client tests against a local server |

Messages play one at a time, in order. A message that fails is dropped, the panel says why, and the
queue carries on. Audio is requested as 24 kHz PCM and starts playing while it is still arriving.

ElevenLabs serves the models two ways, so the client does too (checked against their documentation
in December 2026):

- `eleven_v4_turbo` (default) and `eleven_v3_conversational`: the
  [Text to Dialogue WebSocket](https://elevenlabs.io/docs/api-reference/text-to-dialogue/ttd-websocket).
- Everything else: [`POST /v1/text-to-speech/{voice_id}/stream`](https://elevenlabs.io/docs/api-reference/text-to-speech/stream).

Both send the key in the `xi-api-key` header. A message over the model's
[character limit](https://elevenlabs.io/docs/overview/models) is split at sentence boundaries.
