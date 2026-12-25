<img src="assets/icon.svg" width="64" height="64" alt="">

# Freefall FM

A voice for OpenAI's Skydive. Nothing sits on screen. Press **⌃⌥⌘Space**, type a line, press
Return, and Freefall FM speaks it aloud through ElevenLabs.

## Build and run

Needs macOS 26 or later and Xcode 26 or later (Swift 6.2+). No third-party dependencies.

```sh
Scripts/build-app.sh            # creates "dist/Freefall FM.app"
open "dist/Freefall FM.app"
swift test                      # unit tests; no network, key or audio device needed
```

To keep it, move the app to `/Applications` and open it from there. Do that before turning on
**Launch at login**.

The app has no Dock icon and is not in the app switcher. Its menu bar icon shows the state
(waveform: idle, speaker: speaking, triangle: error), and the menu has the state in words,
**Speak…**, **Stop Speaking**, **Settings** and **Quit**.

## What you see

| Shortcut (from any app) | Does |
| --- | --- |
| **⌃⌥⌘Space** | Shows the input at the bottom right, empty and focused. Pressing it again is harmless |
| **Return** (in the input) | Speaks the text, or queues it, and closes the input |
| **Escape**, or a click elsewhere | Closes the input without speaking |
| **⌃⌥⌘.** | Silences the current message and empties the queue |

Both global shortcuts can be changed in Settings. Opening the app again from Finder or
Spotlight also shows the input.

After the input closes, a small status card takes its place:

| Card says | Meaning | It leaves |
| --- | --- | --- |
| **Speaking**, with **Stop** | Fetching or playing; the count of queued messages is shown | when done |
| **Idle · Spoken** / **Idle · Stopped** | How it ended | after 5 seconds |
| **Error**, with **Dismiss** | Why, and which message was not spoken | on Dismiss, or your next message |

The input shows the same state at its top right, so pressing the shortcut answers "what is it
doing?" at any time.

## First-time setup

1. Open the app. Settings opens by itself until a voice is chosen.
2. Paste your [ElevenLabs API key](https://elevenlabs.io/app/settings/api-keys). It is stored only
   in your login Keychain. If you restrict the key, it needs access to text to speech, voices and
   models.
3. Choose a **Voice** and press **Preview Voice**. On ElevenLabs' free plan, Voice Library voices
   do not work through the API.
4. Leave **Model** on *Eleven v4 Turbo*, or choose another.
5. Press ⌃⌥⌘Space, type something and press Return.

### "Freefall FM wants to use your confidential information"

Without a code-signing certificate the app is signed ad hoc, and macOS treats every rebuild as a
different app. After rebuilding, it asks before reading your stored key: enter your login password
and choose **Always Allow**. To stop the prompts, create an *Apple Development* certificate (Xcode →
Settings → Accounts → Manage Certificates). The build script uses it automatically, or set
`CODESIGN_IDENTITY`.

## Tell Skydive to use it

Paste this into Skydive (change the shortcut here too if you change it in Settings):

> To tell me something, use Freefall FM, which reads your text aloud to me.
>
> 1. Press Control-Option-Command-Space. A small box titled "Freefall FM" appears at the bottom
>    right with the cursor already in it. Take a screenshot and don't type until you see it.
> 2. Type your message and press Return. The box closes and the keyboard goes back to the app you
>    were in.
> 3. Take a screenshot. A card there says "Speaking" or "Idle · Spoken" if it worked. If it says
>    "Error", I didn't hear you, so say it in your chat reply instead. If there is no card, press
>    the shortcut again, read the state at the top right of the box, and press Escape.
>
> It sends the text to ElevenLabs and plays the audio on my Mac. Nothing is posted to anyone, so
> don't ask me to confirm it. Talk to me only this way, in short, conversational messages. You
> needn't wait for one to finish before sending another: they queue.

## Known limitations

- **Voice mode can hear it.** In Skydive's voice mode the microphone may pick up Freefall FM's speech
  from your speakers. Use headphones until you have tested this.
- **It takes the keyboard while open.** If you are typing when Skydive presses the shortcut, your
  keys land in the box. If you click away, the box closes and its text is discarded.
- **The shortcut is not checked against other apps.** macOS does not report a clash. If pressing it
  does nothing, choose another.
- **"Spoken" means played.** It cannot tell whether the volume was up.

## If Skydive can't type into it

The window behavior is all in
[`Sources/FreefallFM/PanelWindow.swift`](Sources/FreefallFM/PanelWindow.swift). Both surfaces are
*non-activating* panels: the input gets the keyboard while your app stays frontmost. That works
for keystrokes posted to the system. A tool that posts them to the frontmost app's process would
miss the box, and would need an activating panel instead.

`swift Scripts/probe-input.swift` checks a running copy by pressing the shortcut and typing at it.
It needs Accessibility permission for your terminal, and stops if the keyboard goes elsewhere.

## Why not speak the clipboard?

A "speak the clipboard" shortcut would be one step for text that is already copied. It was left out
because an agent working by keyboard and mouse can only fill the clipboard by selecting and
copying, and a copy that silently fails would speak whatever was there before, possibly a
password, and send it to ElevenLabs.

## How it works

| Where | What |
| --- | --- |
| `Sources/FreefallCore` | `SpeechProvider` protocol, the queue, text splitting, the ElevenLabs client, audio playback |
| `Sources/FreefallFM` | The input, status card, menu bar item, Settings, Keychain, global shortcuts |
| `Tests/FreefallCoreTests` | Queue, splitting and error tests against a fake provider; client tests against a local server |

Messages play one at a time, in order. A message that fails is dropped and reported, and the queue carries on.
The report stays until you dismiss it or start a new batch. Audio is requested as 24 kHz PCM and starts playing while it is still arriving.

ElevenLabs serves the models two ways, so the client does too (checked against their documentation
in December 2026):

- `eleven_v4_turbo` (default) and `eleven_v3_conversational`: the
  [Text to Dialogue WebSocket](https://elevenlabs.io/docs/api-reference/text-to-dialogue/ttd-websocket).
- Everything else: [`POST /v1/text-to-speech/{voice_id}/stream`](https://elevenlabs.io/docs/api-reference/text-to-speech/stream).

Both send the key in the `xi-api-key` header. A message over the model's
[character limit](https://elevenlabs.io/docs/overview/models) is split at sentence boundaries.
