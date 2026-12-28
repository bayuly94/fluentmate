# FluentMate

Native macOS English conversation tutor for Indonesian learners — menu bar tray app with a Siri-style floating Live Activity, real-time bilingual transcripts, instant grammar corrections, and full-duplex voice calling.

## Features

- **Chat & Roleplay Scenarios:** Practice Daily Conversation, Work & Interview, Travel, or create custom scenarios with selectable proficiency levels (`Beginner`, `Intermediate`, `Advanced`).
- **Dual AI Backends:**
  - **`agy` CLI (No API key required):** Fast persistent NDJSON `stream-json` sessions with automatic session recycling.
  - **Google Gemini API:** Direct API support with Keychain-stored API keys.
- **True Realtime Voice Call (Full-Duplex):**
  - **Gemini Live API (WebSocket PCM 16kHz/24kHz):** Continuous bidirectional streaming with acoustic echo cancellation, live transcripts, and instant barge-in.
  - **AGY CLI Turn-Based Fallback:** On-device Speech Recognition, adaptive endpointing, and per-sentence TTS prefetching.
- **9 Gemini TTS Personas + Local macOS Fallback:** Supports `Fola`, `Arlo`, `Cleo`, `Finn`, `Gero`, `Lora`, `Neno`, `Olin`, and `Tari` via `gemini-3.8-flash-tts` (with smart fallback and in-memory audio caching).
- **Menu Bar Agent + Siri-Style Live Activity:**
  - Runs strictly in the Menu Bar (`LSUIElement`, no Dock clutter) with **Start on Startup** (`SMAppService`).
  - Floating frosted-glass Live Activity at the top-right corner with dynamic height, persistent conversation bubbles, real-time 5-bar mic waveform, and macOS 26-inspired icon-only controls.
- **Automatic Mistakes & Vocabulary Notebook:** Tracks grammar corrections and suggested English vocabulary locally.

## Requirements

- macOS 14.0 (Sonoma) or later
- Swift 6 toolchain / Xcode Command Line Tools (for building from source)
- Optional: [`agy`](https://antigravity.google) CLI installed locally (for API-key-free chat)
- Optional: Google Gemini API Key (stored securely in macOS Keychain for Gemini Live & Gemini TTS)

## Install (`.pkg`)

Download `FluentMate-1.0.0.pkg` from the Releases page and double-click to install `FluentMate.app` into `/Applications`.

## Build from Source

```bash
# Run unit tests
swift test

# Build FluentMate.app bundle
./scripts/build_app.sh

# Build FluentMate-1.0.0.pkg installer
./scripts/build_pkg.sh
```

## License

MIT — see [LICENSE](LICENSE).
