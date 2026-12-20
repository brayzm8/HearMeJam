# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

HearMeJam is a macOS SwiftUI app that listens while the user sings (often with guitar) and identifies the song. It has four tabs: **01 JAM** (10-second take → live transcription → Genius search → lyrics with sing-along), **02 DETECTIVE** (a team of AI agents that identifies the song fully automatically; needs macOS 26 with Apple Intelligence) and **03 BAND** (records 10 s of guitar, detects tempo like FL Studio's "Detect Tempo", then plays a fitting drum beat in time) and **04 VIDEO** (video link or file → transcribe the guitar → tab and fretboard synced to the video).

The project language is German: write code comments, UI strings and README text in German, and talk to the owner in German. Explain things simply; `README.md` is the owner's documentation. When the structure changes, update its folder tree and its "So funktioniert's" section. Public GitHub repository (github.com/brayzm8/HearMeJam): everything committed is public. Keep secrets, personal data and anything that violates third-party terms out of it (see `.gitignore`).

## Build & run

```sh
./build.sh install   # build, sign, copy to /Applications (what the owner uses), then: open /Applications/HearMeJam.app
./build.sh           # build only → build/HearMeJam.app (kills the running app first)
./setup-signing.sh   # once per Mac: self-signed cert in its own keychain
./make-icon.sh       # only when Tools/AppIcon.swift changes
./setup-youtube.sh   # yt-dlp into Tools/yt-dlp for YouTube links (rerun to update), then build.sh install
./setup-guitar.sh    # Demucs + PyTorch + model into Tools/demucs (guitar separation for VIDEO)
./uninstall.sh       # removes everything the app created outside the project folder
```

- The build uses SwiftPM (`Package.swift`, WhisperKit 1.1.1) with **Xcode's** toolchain. `xcode-select` on this Mac points to broken Command Line Tools (swiftc/SDK mismatch). Never run `swift`/`swiftc` without `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. SourceKit errors in VS Code come from the same mismatch, not from the code.
- Stable signing ("HearMeJam Local Signing", bundle id `de.patrick.HearMeJam`) keeps the microphone permission across builds. To reset it: `tccutil reset Microphone de.patrick.HearMeJam`.
- The Genius API token lives in the gitignored `genius-token.txt`, which `build.sh` copies into the bundle, or in the Keychain (`SongFinder.token()`). Never put it into source.

## Tests & verification

There is no test target and no linter. Verify changes with throwaway SwiftPM packages in the scratchpad:

- Copy `Sources/HearMeJam/**/*.swift` except `App/HearMeJamApp.swift` and add your own `main.swift`. Depend on `.package(path: "<project>/.build/checkouts/WhisperKit")` and set `platforms: [.macOS("26.0")]` (tools 5.10 has no `.v26`).
- **Matching/scoring changes:** load real lyrics with `LyricsLoader` and build the "sung" input programmatically from them. Compare `TextAgent.overlap` / `Keywords.score` for the correct song against the best wrong song across several songs (DE + EN), and include generic filler phrases, which must stay low. Print only scores. Never write or print real lyrics in tool calls or output, because the content filter blocks it.
- **UI:** render views with `ImageRenderer` to PNG and look at them. Screen recording isn't permitted, and popovers don't render, so render their content view standalone.
- **Real microphone:** put the test binary into a `.app` with `Resources/Info.plist`, sign it with the local cert, run it via `open -n -W`, write the results to a file, then unregister it with `lsregister -u`. Use `/usr/bin/log` for system logs.
- **BAND tempo changes:** test instead of guessing; the heuristics trade off against each other, so rerun everything:
  - Synthesize strummed guitar with Karplus–Strong plucks, known strum patterns and tempo, ±12 ms jitter. Run `TempoDetector.analyze` on a 10 s window for eighths (D D U U D U), straight eighths, quarters, sixteenths, shuffle, ballad and accents at 62–150 BPM. Check the BPM and how far the predicted beats (including the "1") are from the true ones over the next 10 s.
  - Replay audio in 1024-frame buffers with `AVAudioTime(hostTime:)` through `Listener.process` to check the whole flow: detection time, BPM, groove, when the drums enter.
  - Also replay a **real** session (`band-sitzung.wav`, see below). Real strummed chords behave very differently from the synthetic guitar, and the owner's playing drifts (111 → 115 BPM within 30 s).
  - Known limits: octave errors outside ~65–135 BPM (that's what ½ / ×2 is for), sixteenths above 120 BPM, and a sparse ballad above 120 BPM reads as half time.

## Architecture

Sources are organised as one folder per tab (`Jam/`, `Detective/`) plus `App/` and `Shared/`. `README.md` has the file tree.

### Audio pipeline (Shared/)

- **`Microphone.shared` is the only microphone access.** It holds one `AVAudioEngine`, started at launch by `AppDelegate` (`activate()`), and keeps it running for the app's lifetime; the top bar shows its live INPUT meter. Users register via `addConsumer`/`removeConsumer` and receive **mono** buffers. Voice processing produces several identical channels, so channel 0 is copied.
- Voice isolation means Apple voice processing, toggled by the UserDefaults key `isolatesVoice` (default on). The macOS microphone mode ("Voice Isolation") can only be chosen by the user in system UI; the app opens that UI once per launch.
- Hard rules:
  - Never touch `engine.mainMixerNode`. With voice processing it breaks the engine start (-10875).
  - Never open the mic elsewhere: no `AVAudioRecorder`, no second engine.
- `AudioRecorder` writes JAM takes as AAC `.m4a` through a mic consumer. Recordings are temporary and are deleted at launch and quit. All app data lives in `~/Library/Application Support/HearMeJam/` (`AudioRecorder.storageFolder(_:)`).
- **Speech recognition is Whisper only.** `WhisperEngine` is an actor around WhisperKit with the `large-v3` model (~1.5 GB, downloaded into `Application Support/HearMeJam/Whisper`). It is preloaded and warmed up at launch; the first transcription takes about 20 s.
- `LiveTranscriber` resamples to 16 kHz and re-transcribes the whole current section about every 0.7 s, committing sections every 25 s. As a result, `text` gets rewritten, not just appended.
- Apple's Speech framework was removed on purpose. Do not reintroduce `SFSpeechRecognizer`/`SpeechAnalyzer`.

### Song data (Shared/)

- `SongFinder.searchGenius` searches Genius, drops Genius' own artist pages and sorts by pageviews.
- `LyricsLoader` tries LRCLIB, then lyrics.ovh. AZLyrics was removed before publishing because its terms forbid automated use. Don't add sources whose terms forbid apps, or that need bypassing bot protection or faking a browser User-Agent.
- `LyricsFollower` provides:
  - forward-only line-by-line sing-along tracking
  - the shared `words()` normaliser and Soundex `phoneticKey()`
  - lyrics language detection, which picks the Whisper language for sing-along

### BAND: record, detect tempo, play drums (Band/)

- `Band` (MainActor UI state) and `Listener` (lock-protected, runs on the mic tap thread) form the pipeline. `Microphone.addTimedConsumer` provides buffers with host timestamps. Everything lives on the Mac host clock in seconds: input timestamps minus `inputLatency`, output render timestamps plus output latency.
- The owner explicitly asked for the FL-Studio approach ("Detect Tempo": record, then analyse) after a live-following beat tracker with speaker echo cancellation didn't work in practice. Don't reintroduce live tempo following.
- Flow:
  1. **`OnsetDetector`** detects strums with spectral flux (2048-point FFT `Spectrum`, 10 ms hop, bins up to 5 kHz, `log(1+100·mag)`, median-adaptive threshold, five-frame peak pick). Onset time = window centre + `timingOffset` (9 ms, calibrated with clicks). Used for the live dots, the first strum and the pattern.
  2. The first strum is the "1". `Listener` keeps the last ~12 s of audio; `recordingSeconds` (10) after the first strum it runs **`TempoDetector`** on the window. With fewer than 8 strums or `clarity` < 1.2 it retries every 2 s on the last 10 s. 3 s without a strum resets the first strum.
  3. **`TempoDetector`**:
     - flux curve at 100 Hz;
     - autocorrelation score `fit(beat) + ½·fit(2 beats) + ½·fit(bar)` with a ±3 %-of-a-beat tolerance, times a log-normal prior around 105 BPM (range 60–160);
     - a 3:2 check: prefer a candidate at ×1.5 / ×⅔ whose bar-level fit is clearly higher. D D U U D U fits both 111 and 74 BPM, and ½ / ×2 can't fix a 3:2 error;
     - a grid search (±4 % tempo, phase) on the smoothed curve, later beats weighted more;
     - a least-squares line through the onsets within ±0.1 beat of the grid for the exact tempo and phase.
  4. **`StrumPattern`** turns the analysed strums into 16 steps per bar. Sixteenths only count when odd steps carry ≥25 % of all hits, because late upstrokes aren't sixteenths.
  5. **`Drummer`** generates a `DrumPattern`; the drums enter at the next bar at least 0.4 s ahead.
  6. **`DrumKit`** plays it: its own `AVAudioEngine` with an `AVAudioSourceNode`, never the mic engine. `DrumSequencer` schedules hits on *predicted* beat times inside the render callback, shifted earlier by the measured latency (UserDefaults `bandLatency`, "MESSEN" runs 8 clicks).
- While the drums play, the tempo is fixed and `Listener.process` ignores the mic (it only keeps recording diagnostics). That is why speaker bleed is no longer a problem. A new tempo means stop and start again.
- `BandDiagnostics` saves the last session: `band-sitzung.wav` (mic audio, including the drums) and `band-sitzung.txt` (every onset, the first strum, each detection attempt with clarity and candidates, the groove choice, the click results).
  - Both files land in App Support and are deleted on quit and launch, so read them while the app is still open.
  - Ask the owner to play a session before tuning thresholds.
- While BAND runs, `Microphone.hearsInstruments = true` turns voice isolation off, because it suppresses the guitar.

### DETECTIVE: agent team (Detective/)

- `Team/Agent.swift`:
  - the `Agent` enum has one case per agent and holds only its name
  - `AgentTeam.shared` stores on/off as a *disabled* set (`disabledAgents`), so new agents start enabled
- `Team/AgentPanel.swift` holds the sliders button (top right) and its popover: an "AGENTEN n / m AKTIV" header plus one row per agent with its name and a switch. The owner explicitly wants no icons, descriptions, or tool names there.
- To add an agent, add an `Agent` case and a new folder next to `TextAgent/`. No coordinator merges suspects from several agents yet: `DetectiveView` binds directly to `TextAgent`, so a coordinator will be needed with the second agent.
- `TextAgent` (FoundationModels) runs continuous rounds while it listens:
  1. **Interpret:** the model proposes three corrected versions of the misheard text (`@Generable Corrections`).
  2. **Broad search (deterministic):** `SearchSongsTool.run(query: nil)` searches in parallel with the corrections, a keyword query, and spread windows of the transcript, then auto-checks the top candidates.
  3. **Agent:** a `LanguageModelSession` with the tools `searchSongs`/`checkLyrics` (`TextAgentTools.swift`) searches further on its own.
- **Scoring and the solved decision are code, never the model.** The local model is unreliable (guardrail errors, rate limits), so keep critical steps deterministic.
  - `overlap()` returns the better of two tracks:
    - **Passage track:** contiguous passages, one error allowed per passage, phonetic matches count 0.9; a "proof rule" gives 100 %.
    - **`Keywords` word track:** distinctive words in any order; capped at 80 %; needs ≥5 keywords with total weight ≥4.
  - `solveIfConvincing()` requires:
    - ≥6 words and ≥60 %
    - no rival with a different title within 10 points
    - below 100 %: a check of other versions of the same title (cover vs. original)

### VIDEO: transcribe a guitar video (Video/)

- `VideoSource` turns the link field into a local file: local path, direct media link (download), or yt-dlp for YouTube & co. The owner wants nothing installed globally: `setup-youtube.sh` pip-installs `yt-dlp[default]` into `Tools/yt-dlp` (`--target`, no cache) and records the Python in `python-path.txt`; `build.sh` copies it into `Contents/Resources/yt-dlp` (`cp -Rp`, keeps .pyc valid) and signs its `.so` files. The app runs it as `python -I -B -c "…from yt_dlp import main…"` (`-B`: never write into the signed bundle), falling back to a yt-dlp in Homebrew / `/usr/local/bin` / `~/.local/bin`. It passes `--js-runtimes node:…` when only Node.js is available (YouTube needs a JS runtime). Don't make the app or a script download and run yt-dlp on its own: an auto-installer was refused by the permission classifier. `uninstall.sh` removes everything outside the project folder; extend it when the app stores something new. Videos live in `App Support/HearMeJam/Video`, deleted at launch and quit.
- "MIT BAND" (UserDefaults `videoWithBand`, default on) first runs `GuitarSeparator`: the video's audio as 44.1 kHz 16-bit stereo WAV → `Resources/separate_guitar.py` (Demucs `htdemucs_6s`, MPS with CPU fallback) → guitar stem WAV in the Video folder. Demucs, PyTorch and the model live in `Tools/demucs` (`setup-guitar.sh`, ~1 GB, `TORCH_HOME` points there); it is too big to bundle, so `build.sh` writes the absolute `Tools` path to `Resources/tools-path.txt`. `ToolRunner` starts both yt-dlp and Demucs and parses "NN%" progress. Tempo is still measured on the full mix. The owner's real test video is a full-band live recording (*Sultans of Swing*, 11 min): without separation, vocals, bass and keys flood the tab.
- `NoteTranscriber` runs **Basic Pitch** (`Resources/BasicPitch.mlpackage`, compiled by `build.sh` into `BasicPitch.mlmodelc`): 22 050 Hz mono, 2 s windows, note creation ported from `note_creation.py`. Frames below −60 dB are zeroed (the model outputs every pitch on digital silence). Each note also carries `bend` (contour, semitones per frame) and `attack` (dB rise at the onset).
- `GuitarTab.arrange`: `joinFragments` (same pitch, gap < 80 ms, no attack → one note; ~⅓ of Basic Pitch notes on real guitar are such fragments) → techniques → `droppingGhosts` (no attack, no technique, not with a picked note, and rang before or amplitude < 0.45) → chord segments (chroma every 0.1 s, Viterbi with a change cost, short runs/fading subsets merged, gaps < 4 s hold the previous chord, boundaries snapped to the onset of new tones) → voicing per segment from a library (E/A/D shapes + open chords) scored against heard pitches and hand movement → string/fret per note via a **hand-position Viterbi** (`place`: state = index-finger fret 1…17, reach h…h+3, stretch h−1/h+4 cost 0.5, open strings always; notes starting within 50 ms form a group on distinct strings, max 6; unreachable notes are dropped; moving costs 1 + 0.3·Δ, less after pauses; voicing positions −0.8; legato moved onto the source string afterwards) → style. On the reference video this cut unplayable groups 7 % → 1 % and same-string collisions 96 → 2. The owner reports remaining wrong *strings* (same pitch on the neighbouring string): audio alone can't decide, hence `FretboardVision`.
- Music theory (`Scales.swift`, the owner asked for it explicitly: "mehr Musiktheorie"): `Scale.sections` picks per 16 s window the best of minor/major pentatonic, blues, minor, major (coverage − size penalty + tonic weight; switches only if > 0.08 better than the overall scale). Used for: chord prior ×1.04/0.96 for chords inside `parentClasses` (minor includes the major 7th → V is major); dropping weak (< 0.5) short (< 0.2 s) out-of-scale notes; a box bonus in `place` (−0.35 × normalised count of the key's *pentatonic* notes under frets h…h+3 – open strings must not count, or position 1 always wins); `degree(of:)` for Roman numerals in the UI. Chord shapes are re-picked after placement (`matchingVoicings`) and at display time near the current hand (`voicing(of:at:)`), otherwise a Bb shape at fret 1 is shown while the notes are played at fret 13. Strummed = sequential onsets (≥ 3 strings spread ≥ 8 ms; ≥ 45 % of notes in such groups and one with ≥ 4 strings); simultaneous onsets are picking or re-detected ringing strings.
- `attack` is the rise of 3–9 kHz energy (pick/nail click), floored at the track's 10th-percentile level; broadband level didn't work on real guitar because other strings keep ringing.
- `FretboardVision` (work in progress, not wired into `VideoStudio` yet): Vision hand pose (left hand = fretting) → neck angle by maximising row-edge peakiness (works) → fretboard band (mostly works) → fret wires as ridges + RANSAC geometric grid (unreliable at 360p) → numbering by inlay pattern (not yet working). Verify with rendered overlays of aligned neck strips; the reference is a close-up guitar lesson video. No accounts: the owner declined a Songsterr account, so no tab lookups (Songsterr only serves tab content via OAuth; don't scrape).
- `Techniques`: bend = rise ≥ 1 semitone within a note, or a slow legato rise of 1–3 semitones, or up-and-back legato to the same pitch (bend + release); legato = new note with `attack` < 4 dB right after the previous one; slide if the contour shows ≥ 2–3 frames between the pitches, else hammer-on / pull-off. Strummed = ≥ 2 onset groups with ≥ 4 strings and ≥ 25 % of groups. Strum times come from `OnsetDetector`; strum direction was tried (spectral centroid slope) and removed because it didn't separate.
- `VideoStudio` is owned by `ContentView` so switching tabs keeps the video. The display reads `AVPlayer.currentTime()`; `pausedTime` keeps it in sync while paused or scrubbing. Speeds 50/75/100 % with `.spectral` pitch algorithm.
- Verify analysis with synthetic guitar in a scratch package: variable-length Karplus–Strong (`pitch(t)`) for bends, slides, hammer-ons (no new excitation); check chords, boundaries, techniques, style over several runs (the noise excitation is random).

### README

- `README.md` is styled for GitHub (centered title, shields badges, banner, alerts, screenshots, mermaid diagram, collapsible details). The owner wants it to **explain the app to users**: the motivation (keep playing guitar instead of searching the web), how it works (speech recognition, song search, tempo, note detection), and per tab what you can do, when it pays off and a "Noch nicht perfekt" note. It must say clearly that the app is **early stage**. Focus is song recognition (JAM, DETECTIVE) and VIDEO; BAND (tempo/drums) doesn't work reliably yet, so the README only describes it as an idea in progress ("In Arbeit: der Beatmaker"), without screenshot or tempo claims. No development history ("what went wrong") in it. Keep numbers honest: only measured values. The folder tree and "So funktioniert's" steps stay (inside `<details>`).
- `assets/*.png` are rendered from the real views with `ImageRenderer` in a scratch package (TextField, keyboard shortcuts and `onDrop` must be stripped there, or the renderer draws a yellow "not supported" placeholder). The VIDEO shots use the synthetic test guitar, never real songs or video frames: tabs and stills of other people's songs don't belong in the public repo.

## UI conventions

- Every size, padding, and font is multiplied by the global `ui` (1.3) from `Shared/Components.swift`.
- Use the `Theme` colours and fonts there: black background, blue→purple `accent`, monospaced uppercase labels, compressed display font, serif italic for sung text.
- Reuse the existing components (`RecordButton`, `TextAction`, `KeyCap`, `OnOffSwitch`, `Hairline`, `StatusDot`, `LevelMeter`).
- The window is fixed at 760×480 × `ui` with `.preferredColorScheme(.dark)`.
