<div align="center">

# 🖐️ TouchDeck

**Turn your MacBook trackpad into a free, customizable interactive control deck.**

Edge sliders · Top-bar action buttons · Shape & letter drawing · Compact volume/brightness bar · Taptic Engine haptics

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/devaakash1905/TouchDeck/releases)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-0A84FF?style=flat-square)](https://github.com/devaakash1905/TouchDeck/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-30D158?style=flat-square)](LICENSE)
[![Built by @devaakash1905](https://img.shields.io/badge/Author-%40devaakash1905-BF5AF2?style=flat-square&logo=github)](https://github.com/devaakash1905)

**Built free & open-source by [Aakash Paul (@devaakash1905)](https://github.com/devaakash1905)** — give it a **Star ⭐** if you like it!

<br/>

![TouchDeck Animated Demo](docs/touchdeck-demo.gif)

<br/>

![TouchDeck Trackpad Control Map](docs/touchdeck-layout.png)

</div>

---

## How to Use TouchDeck (Quick Start)

1. **Open TouchDeck** — You'll see **TouchDeck Studio** with a live interactive mirror of your trackpad where you can test every zone and customize your layout.
2. **Close the window** — TouchDeck keeps running **silently in the background** from the menu bar icon (`hand.draw`). **No cluttered trackpad preview on screen!**
3. **Hold `⌘` (Command)** whenever you want to use your trackpad as a control deck:
   - **Left Edge →** Slide up/down to adjust **Display Brightness** (a compact frosted pill shows your level, then fades out after 1 second).
   - **Right Edge →** Slide up/down to adjust **System Volume** (with Taptic Engine detent ticks + compact pill).
   - **Top Edge →** Slide along the 5 buttons and lift your finger on one to trigger it.
   - **Middle Area →** Draw a letter or shape (like `C`, `N`, `S`, `W`, `M`, `L`, `○`, `→`) and lift to launch apps or commands.
   - **Bottom Edge →** Tap or swipe for **Prev / Play-Pause / Next** media controls.
4. **Release `⌘`** — Your trackpad instantly goes back to normal cursor control. Quick keyboard shortcuts (`⌘C`, `⌘V`, `⌘Tab`, `⌘Space`) keep working naturally thanks to the smart hold delay (`180 ms`) and instant key-down cancel.

*(Prefer a different trigger key? Switch between `⌘`, Right `⌘`, `⌥ Option`, Right `⌥`, `⌃ Control`, or `fn` anytime in **TouchDeck Studio → Overview**.)*

---

## All Features

### 1. Edge Sliders + Compact Background Bar
- **Left edge:** Display Brightness (via `DisplayServices`) — switchable to Volume, Smooth Scroll, or Disabled.
- **Right edge:** System Volume (via `CoreAudio`) — switchable to Brightness, Smooth Scroll, or Disabled.
- **Compact 16-segment pill indicator** appears cleanly near the bottom of your screen while sliding in the background (label + live percentage, no bulky icon) and auto-fades out after 1 second. Also flashes when you toggle Mute.
- **Taptic Engine haptic ticks** at each step on Force Touch trackpads.

### 2. Customizable Top-Edge Buttons (Software Touch Bar)
Default layout (add up to 6 buttons, reorder, change icons/colors/actions in **Studio → Top Buttons**):

| Slot | Default Action |
| :---: | :--- |
| 1 | **Capture** — Interactive area screenshot to clipboard |
| 2 | **Mute** — Toggle system audio mute |
| 3 | **Play** — Play / Pause media |
| 4 | **Windows** — Mission Control |
| 5 | **Lock** — Lock Screen |

Supported action types: **System Actions**, **Open App**, **Open URL**, **Apple Shortcuts**, **Type Text**, **Keystrokes**, and **Shell Commands**.

### 3. Center Shape & Letter Drawing Pad
Powered by a fast **$1 Unistroke Recognizer** + directional swipe detection.

| Draw | Default Action |
| :---: | :--- |
| `○` | Play / Pause |
| `C` | Open Calculator |
| `N` | Open Notes |
| `S` | Open Safari |
| `W` | Open Weather |
| `M` | Open Music |
| `L` | Lock Screen |
| `Z` | Capture Area (Screenshot to Clipboard) |
| `V` | Toggle Mute (shows compact bar) |
| `✓` | Toggle Dark Mode |
| `→` | Next Track |
| `←` | Previous Track |

**Create your own shapes:** Open **TouchDeck Studio → Gestures → Record New Shape**, draw a single stroke (on your physical trackpad or with your mouse inside the box), give it a name/symbol, and assign any action!

### 4. Bottom Strip
Switch between:
- **Media Transport** — Prev / Play-Pause / Next *(default)*
- **Switch Tabs** — `⌃⇧⇥` / `⌃⇥`
- **Switch Spaces** — `⌃←` / `⌃→`
- **Disabled**

### 5. Studio Window & Background Mode
- **Inside TouchDeck Studio:** Full live trackpad mirror to visualize touches, test sliders/buttons, and draw gestures.
- **After closing Studio:** Runs quietly in the menu bar with zero floating trackpad preview — only the slim brightness/volume bar shows briefly when you adjust levels.
- Optional **Floating trackpad HUD** toggle inside Studio → Overview if you ever want the full deck overlay visible.

---

## Download & Install (Free)

### Option 1: Prebuilt App (Recommended)
1. Download **`TouchDeck-v1.1.0-macos-arm64.zip`** from the [Latest Release](https://github.com/devaakash1905/TouchDeck/releases/latest).
2. Unzip and drag **`TouchDeck.app`** into `/Applications`.
3. Because TouchDeck is free and ad-hoc signed (not notarized with a paid Apple Developer ID), on first launch either **Right-click → Open** once, or run:
   ```bash
   xattr -cr /Applications/TouchDeck.app
   ```
4. In **TouchDeck Studio → Overview**, click **Grant Access** next to **Accessibility Needed** (System Settings → Privacy & Security → Accessibility → enable **TouchDeck**) so it can freeze your cursor while holding `⌘` and trigger shortcuts.

### Option 2: Build from Source
Requirements: macOS 14+ (Apple Silicon), Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/devaakash1905/TouchDeck.git
cd TouchDeck
./build_app.sh
open TouchDeck.app
```

---

## Requirements & Privacy

- **macOS 14.0 (Sonoma) or later**
- **Built-in MacBook Force Touch Trackpad** or **Apple Magic Trackpad**
- Uses Apple's `MultitouchSupport.framework` and `DisplayServices.framework` dynamically via `dlopen`/`dlsym`.
- All settings are stored locally at `~/Library/Application Support/TouchDeck/config.json`. **Zero telemetry, zero tracking, zero network requests.**

---

## Support & Follow the Creator

**TouchDeck** is created and maintained by **Aakash Paul** ([@devaakash1905](https://github.com/devaakash1905)).

- ⭐ **Star this repo** if you love free, open-source Mac tools!
- 👤 **Follow [@devaakash1905](https://github.com/devaakash1905)** on GitHub for more free projects and updates.
- 🐛 Found a bug or have a cool feature idea? Open an [Issue](https://github.com/devaakash1905/TouchDeck/issues) or submit a Pull Request!
- 📣 Share TouchDeck with fellow Mac users!

---

## License

Released under the [MIT License](LICENSE). Free to use, modify, and share.
