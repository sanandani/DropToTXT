# DropToTXT

A small native SwiftUI macOS app that uses the local `mlx-whisper-long` engine to turn an M4A recording into a plain UTF-8 transcript. Audio processing stays on this Mac.

## Build

Open `DropToTXT.xcodeproj` in Xcode and build the **DropToTXT** scheme (macOS 13 or newer, Apple Silicon). The app is configured for an unsigned local build.

Command line build with full Xcode:

```sh
xcodebuild -project DropToTXT.xcodeproj -scheme DropToTXT -configuration Release -derivedDataPath build build
```

If Xcode is unavailable but the macOS SDK Command Line Tools are installed, `./build-local.sh` produces a locally signed app bundle at `build/DropToTXT.app`.

## Dependencies

The app expects the existing local setup:

- Python interpreter: `~/whisper-env/bin/python`
- Engine script: `~/Projects/Interview experiences/mlx-whisper-long/skills/mlx-whisper-long/scripts/transcribe_long.py`
- `mlx-whisper` installed in that Python environment
- FFmpeg installed, for example with `brew install ffmpeg`
- Model: `mlx-community/whisper-large-v3-turbo` (downloaded by mlx-whisper as needed)

The app calls Python with Foundation `Process` and separate arguments. It prepends the selected interpreter's `bin` directory and standard Homebrew and system locations to `PATH`, so the engine can find `mlx_whisper`, `ffmpeg`, and `ffprobe` when launched from Finder without loading a shell profile. Select the Python interpreter from the environment where `mlx-whisper` is installed (usually `~/whisper-env/bin/python`). If the default interpreter or script path is unavailable, use the Locate buttons in the app. The output folder is selected with the native folder picker and remembered between launches.

The long-form script segments and merges recordings in 20-minute chunks. Drop an `.m4a` or choose **Browse…**, choose an output folder, then click **Transcribe**. Existing transcripts are preserved; repeat exports receive names such as `Interview (2).txt`.
