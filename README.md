# Notch Quran

A 100% offline, ultra-lightweight native **macOS 14+** Quran player living seamlessly in your MacBook notch—with an expandable desktop reader window—built in Swift (SwiftUI, AppKit, AVFoundation). https://hamdan-fareed.github.io/notch-quran-website

## Features

- **Notch-Native Utility (`LSUIElement`)**: Lives quietly in your MacBook notch (with a centered top-edge fallback on non-notch external displays) across all Spaces and full-screen apps.
- **Symmetrical Notch States**:
  - **Idle / Paused**: Subtle ultra-translucent pill tucked beneath the notch.
  - **Playing**: Strictly symmetrical wings—animated waveform bars on the left, current Surah name on the right.
  - **Context-Aware Open/Close**:
    - **Hover** over the notch (~200ms intent delay) to peek; auto-collapses (~400ms grace delay) when your cursor leaves.
    - **Global Shortcut (`⌥Q` by default, customizable in Settings)** keeps the drawer pinned open even when your cursor moves away, until you press `⌥Q` again or `Esc`.
- **Expandable Desktop Window (`⤢`)**: Pop out a resizable standalone window with the exact same interface; closing it keeps playback running seamlessly in the notch.
- **100% Offline English Reader**:
  - Full Hilali & Khan English translation (6,236 verses across all 114 surahs, footnotes stripped cleanly).
  - Real-time active verse highlight (`#113333` Storm Green) with smooth auto-scroll, click-to-jump, and one-click hover copy (`"..." — Surah X:Y`).
  - Searchable Surah and Ayah selectors, auto-advance between surahs, and macOS Media Keys support.
- **3 Built-In Offline Reciters (All 114 Surahs)**:
  - Abu Bakr al-Shatri
  - Maher al-Muaiqly
  - Yasser al-Dosari
- **Custom Offline Reciter Alignment (Embedded Munajjam)**:
  - Drop local `.mp3` / `.m4a` files (single surah or `001.mp3`–`114.mp3` folder) in **Settings → Reciters & Custom Audio** to compute exact ayah timestamps 100% offline—no Python, pip, or FFmpeg install required by end users.
  - Or import pre-aligned `.zip` reciter packs (e.g. `Nasser-al-Qatami.zip` from Releases) for instant zero-wait setup.

---

## Installation (For Users)

### Requirements
- **macOS 14.0 (Sonoma)** or later
- **Apple Silicon (arm64)** Mac

### Step 1: Download from GitHub Releases
1. Go to the [**Releases**](../../releases) page of this repository.
2. Download **`Notch-Quran.dmg`**.
3. *(Optional)* Download any extra pre-aligned reciter pack `.zip` files (such as `Nasser-al-Qatami.zip`) if listed in the release assets.

### Step 2: Install into Applications
1. Double-click **`Notch-Quran.dmg`** to mount it.
2. Drag **`Notch Quran.app`** into the **`Applications`** folder shortcut inside the DMG window.
3. Eject the mounted DMG volume.

### Step 3: First Launch (Bypassing macOS Gatekeeper)
Because **Notch Quran** is distributed independently and **ad-hoc signed** without a paid Apple Developer ID certificate, macOS Gatekeeper will warn that the app is from an unidentified developer on first launch.

Use **either** of these methods once:

#### Method A — Finder (No Terminal needed)
1. Open `/Applications` in **Finder**.
2. **Control-click (or Right-click)** `Notch Quran.app` → click **Open**.
3. If macOS still blocks it (on macOS Sequoia/Sonoma):
   - Open **System Settings → Privacy & Security**.
   - Scroll down to the **Security** section and click **Open Anyway** next to *"Notch Quran was blocked..."*.
   - Confirm **Open**.

#### Method B — Terminal (One-liner)
Remove the macOS download quarantine attribute and launch:
```bash
xattr -cr "/Applications/Notch Quran.app"
open "/Applications/Notch Quran.app"
```

> **Note:** Notch Quran runs as a menu-bar/notch utility (`LSUIElement = true`), so it will **not** show a Dock icon. Look just below your MacBook notch (or top-center on an external display) for the subtle pill, or press **`⌥Q`** to open the drawer.

---

## Importing Extra Pre-Aligned Reciter Packs (`.zip`)
If you downloaded a reciter `.zip` pack (e.g., `Nasser-al-Qatami.zip`) from Releases:
1. Open the Notch Quran drawer (`⌥Q` or hover the notch).
2. Click the **Settings (`⚙`)** button in the top-right header.
3. Scroll to **Reciters & Custom Audio** → click **Import .zip Pack** (or drag and drop the `.zip` file onto the drop zone).
4. Select the new reciter from the reciter dropdown on the main player bar.

---

## Building from Source (For Developers)

The repository is **100% self-contained**: `Resources/` already includes the Figtree fonts, Hilali & Khan English translation (`6,236` verses), chapter metadata, app icon, and all **3 built-in reciters** (114 surahs each for **Abu Bakr al-Shatri**, **Maher al-Muaiqly**, and **Yasser al-Dosari**)—no extra audio or data downloads are needed after cloning.

### Prerequisites
- macOS 14+ with **Xcode Command Line Tools** (`xcode-select --install`, Swift 5.9+)
- **Python 3.10+** (only needed if building the embedded Munajjam sidecar)
- **FFmpeg** (`brew install ffmpeg`, only needed if regenerating audio)

### 1. Build the Embedded Offline Munajjam Sidecar *(optional — only needed for custom MP3 alignment)*
Builds the self-contained `build/MunajjamEngine/` directory (`munajjam-cli`, quantized CTranslate2 `tarteel-ai/whisper-base-ar-quran`, and static macOS `ffmpeg`):
```bash
./scripts/build_munajjam_sidecar.sh
```

### 2. Build `Notch Quran.app` & `Notch-Quran.dmg`
Compiles in release mode via `swift build -c release`, bundles all offline `Resources/` & `MunajjamEngine/`, ad-hoc signs all nested binaries, and packages `Notch-Quran.dmg`:
```bash
./build_app.sh
```

> *(Optional)* If you ever want to regenerate the bundled icon, text, or audio from scratch, see `scripts/prepare_app_icon.py`, `scripts/prepare_offline_assets.py`, and `scripts/fetch_everyayah_reciters.py`.
