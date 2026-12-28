<div align="center">

# 🖐️ TouchDeck

**Turn your MacBook trackpad into a free, customizable interactive control deck.**

Edge sliders · Top-bar action buttons · Shape & letter drawing · Taptic Engine haptics · 100% Free & Open Source

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/devaakash1905/TouchDeck/releases)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-0A84FF?style=flat-square)](https://github.com/devaakash1905/TouchDeck/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-30D158?style=flat-square)](LICENSE)
[![Built by @devaakash1905](https://img.shields.io/badge/Author-%40devaakash1905-BF5AF2?style=flat-square&logo=github)](https://github.com/devaakash1905)

**Built by [Aakash Paul (@devaakash1905)](https://github.com/devaakash1905)** — if TouchDeck saves you time or money, give it a **Star ⭐** and share it with fellow Mac users!

</div>

---

## Why TouchDeck?

Paid trackpad utilities charge a fee just to unlock your own Mac's Force Touch trackpad. **TouchDeck** gives everyone the same fluid, native macOS experience for **$0 — forever, open source, and MIT licensed**.

Hold a modifier key (default: **Command `⌘`**) to temporarily turn your trackpad into a tactile control surface. Release it and you're immediately back to normal cursor control — **with no cluttered floating overlay** when you close the app window.

---

## Features

- **Left & Right Edge Sliders**
  - Slide up/down on the **left edge** for **Display Brightness** (or switch to Volume / Smooth Scroll / Disabled).
  - Slide up/down on the **right edge** for **System Volume** (or switch to Brightness / Smooth Scroll / Disabled).
  - Crisp Taptic Engine detent ticks at every step.
  - **Native macOS-style Brightness & Volume Indicator** — frosted 16-segment HUD pill (just like pressing your keyboard keys) fades in while sliding in the background and auto-hides after 1 second.
- **Top Edge Action Row**
  - Software Touch Bar with up to **6 customizable buttons** (default: Capture Area, Mute, Play/Pause, Mission Control, Lock Screen).
  - Supports **System Actions, Open App, Open URL, Apple Shortcuts, Type Text, Keystrokes, and Shell Commands**.
- **Center Gesture Drawing Pad**
  - Draw single-stroke letters or shapes in the middle of your trackpad using a fast **$1 Unistroke Recognizer**.
  - Record your own custom shapes right inside **TouchDeck Studio** (using either your physical trackpad or mouse/pointer!).
- **Bottom Transport Strip**
  - Quick **Prev / Play-Pause / Next** media controls (switchable to **Switch Tabs** or **Switch Spaces**).
- **Smart Shortcut Safety**
  - Configurable hold delay (`180 ms` default) and instant cancel on any key press so `⌘C`, `⌘V`, `⌘Tab`, and `⌘Space` always work naturally.
- **Runs Silently in the Background**
  - Preview and test your trackpad inside the **TouchDeck Studio** window while it's open.
  - Close the window and TouchDeck keeps running quietly in the menu bar — no floating overlay cluttering your screen (optional HUD toggle available in Settings if you ever want it).
- **Native Hardware Haptics**
  - Direct Taptic Engine feedback via `MTActuator` with `NSHapticFeedbackManager` fallback.

---

## Default Gestures

| Draw | Action |
| :---: | :--- |
| `○` | Play / Pause |
| `C` | Open Calculator |
| `N` | Open Notes |
| `S` | Open Safari |
| `W` | Open Weather |
| `M` | Open Music |
| `L` | Lock Screen |
| `Z` | Capture Area (Screenshot to Clipboard) |
| `V` | Toggle Mute |
| `✓` | Toggle Dark Mode |
| `→` | Next Track |
| `←` | Previous Track |

*You can toggle, tweak, or record unlimited custom shapes in **TouchDeck Studio → Gestures**.*

---

## Download & Install (Free)

### Option 1: Prebuilt App (Recommended)
1. Download **`TouchDeck-v1.1.0-macos-arm64.zip`** from the [Releases](https://github.com/devaakash1905/TouchDeck/releases) page.
2. Unzip and drag **`TouchDeck.app`** into `/Applications`.
3. Because TouchDeck is free and not notarized with a paid Apple Developer ID, on first launch macOS may show a Gatekeeper warning — either **Right-click → Open** once, or run:
   ```bash
   xattr -cr /Applications/TouchDeck.app
   ```
4. Open **TouchDeck** and click **Grant Access** next to **Accessibility Needed** (System Settings → Privacy & Security → Accessibility → enable **TouchDeck**) so it can freeze your cursor while holding `⌘` and trigger shortcuts.

### Option 2: Build from Source
Requirements: macOS 14+ (Apple Silicon), Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/devaakash1905/TouchDeck.git
cd TouchDeck
./build_app.sh
open TouchDeck.app
```

*(Note: `build_app.sh` compiles with `swiftc` directly against macOS SDKs — if your Command Line Tools only have a newer SDK version, adjust the `-sdk` path in `build_app.sh`.)*

---

## Requirements & Notes

- **macOS 14.0 (Sonoma) or later**
- **Built-in MacBook Force Touch Trackpad** or **Apple Magic Trackpad**
- Uses Apple's private `MultitouchSupport.framework` and `DisplayServices.framework` loaded dynamically via `dlopen`/`dlsym` — so it cannot be distributed on the Mac App Store, only directly via GitHub (open source & auditable!).
- All settings are stored locally at `~/Library/Application Support/TouchDeck/config.json`. Zero telemetry, zero tracking, zero network requests.

---

## Support & Follow the Creator

**TouchDeck** is created and maintained by **Aakash Paul** ([@devaakash1905](https://github.com/devaakash1905)).

- ⭐ **Star this repo** if you love free, open-source Mac tools!
- 👤 **Follow [@devaakash1905](https://github.com/devaakash1905)** on GitHub for more free projects and updates.
- 🐛 Found a bug or have a cool gesture idea? Open an [Issue](https://github.com/devaakash1905/TouchDeck/issues) or submit a Pull Request!
- 📣 Share TouchDeck with your friends, on Reddit, X, or Hacker News — it helps keep open-source Mac utilities alive!

---

## License

Released under the [MIT License](LICENSE). Free to use, modify, and share.
