#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT_DIR/TouchDeck.app"
ICONSET_DIR="$ROOT_DIR/.build/AppIcon.iconset"

echo "▶ Building TouchDeck (release)..."
mkdir -p "$ROOT_DIR/.build/release"
SDK_ARGS=()
if [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    SDK_ARGS=(-sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk)
fi
swiftc -O \
    -swift-version 5 \
    "${SDK_ARGS[@]}" \
    -target arm64-apple-macosx14.0 \
    -framework AppKit \
    -framework SwiftUI \
    -framework CoreAudio \
    -framework AudioToolbox \
    -framework CoreGraphics \
    -framework Carbon \
    -framework IOKit \
    -framework ApplicationServices \
    "$ROOT_DIR"/Sources/TouchDeck/*.swift \
    -o "$ROOT_DIR/.build/release/TouchDeck"

echo "▶ Generating app icon..."
mkdir -p "$ICONSET_DIR"
cat << 'EOF' > "$ROOT_DIR/.build/make_icon.swift"
import AppKit

func renderIcon(size: Int, outURL: URL) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return }
    NSGraphicsContext.current = ctx
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = CGFloat(size) * 0.08
    let card = rect.insetBy(dx: inset, dy: inset)
    let radius = CGFloat(size) * 0.22

    // Background rounded square gradient
    let path = NSBezierPath(roundedRect: card, xRadius: radius, yRadius: radius)
    let grad = NSGradient(colors: [
        NSColor(srgbRed: 0.07, green: 0.12, blue: 0.24, alpha: 1),
        NSColor(srgbRed: 0.03, green: 0.05, blue: 0.10, alpha: 1)
    ])!
    grad.draw(in: path, angle: -45)

    // Border glow
    NSColor(srgbRed: 0.35, green: 0.80, blue: 1.0, alpha: 0.55).setStroke()
    path.lineWidth = max(1, CGFloat(size) * 0.022)
    path.stroke()

    // Mini trackpad edge sliders
    let pad = card.insetBy(dx: card.width * 0.13, dy: card.height * 0.16)
    let barW = pad.width * 0.11

    let leftBar = NSRect(x: pad.minX, y: pad.minY, width: barW, height: pad.height * 0.68)
    NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 0.85).setFill()
    NSBezierPath(roundedRect: leftBar, xRadius: barW * 0.45, yRadius: barW * 0.45).fill()

    let rightBar = NSRect(x: pad.maxX - barW, y: pad.minY, width: barW, height: pad.height * 0.82)
    NSColor(srgbRed: 0.35, green: 0.78, blue: 0.98, alpha: 0.90).setFill()
    NSBezierPath(roundedRect: rightBar, xRadius: barW * 0.45, yRadius: barW * 0.45).fill()

    // Glowing gesture wave in center
    let wave = NSBezierPath()
    wave.move(to: NSPoint(x: pad.midX - pad.width * 0.22, y: pad.midY - pad.height * 0.16))
    wave.curve(
        to: NSPoint(x: pad.midX + pad.width * 0.22, y: pad.midY + pad.height * 0.16),
        controlPoint1: NSPoint(x: pad.midX - pad.width * 0.04, y: pad.midY + pad.height * 0.34),
        controlPoint2: NSPoint(x: pad.midX + pad.width * 0.04, y: pad.midY - pad.height * 0.34)
    )
    wave.lineCapStyle = .round
    wave.lineWidth = max(1.5, CGFloat(size) * 0.065)
    NSColor(srgbRed: 0.39, green: 0.82, blue: 1.0, alpha: 0.35).setStroke()
    wave.stroke()

    wave.lineWidth = max(1, CGFloat(size) * 0.032)
    NSColor.white.setStroke()
    wave.stroke()

    ctx.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: outURL)
    }
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]
for (name, sz) in specs {
    renderIcon(size: sz, outURL: outDir.appendingPathComponent(name))
}
let icnsOut = URL(fileURLWithPath: CommandLine.arguments[2])
var body = Data()
let icnsEntries: [(String, String)] = [
    ("icp4", "icon_16x16.png"),
    ("ic11", "icon_16x16@2x.png"),
    ("icp5", "icon_32x32.png"),
    ("ic12", "icon_32x32@2x.png"),
    ("ic07", "icon_128x128.png"),
    ("ic13", "icon_128x128@2x.png"),
    ("ic08", "icon_256x256.png"),
    ("ic14", "icon_256x256@2x.png"),
    ("ic09", "icon_512x512.png"),
    ("ic10", "icon_512x512@2x.png")
]
for (fourCC, filename) in icnsEntries {
    let url = outDir.appendingPathComponent(filename)
    if let pngData = try? Data(contentsOf: url) {
        body.append(contentsOf: fourCC.utf8)
        var chunkLen = UInt32(pngData.count + 8).bigEndian
        withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
        body.append(pngData)
    }
}
var icns = Data("icns".utf8)
var totalLen = UInt32(body.count + 8).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(body)
try? icns.write(to: icnsOut)
EOF

echo "▶ Packaging TouchDeck.app..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/.build/release/TouchDeck" "$APP_DIR/Contents/MacOS/TouchDeck"
cp "$ROOT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"
swift "$ROOT_DIR/.build/make_icon.swift" "$ICONSET_DIR" "$APP_DIR/Contents/Resources/AppIcon.icns"

echo "▶ Ad-hoc signing..."
codesign --force --deep --sign - "$APP_DIR"

echo "✅ Done: $APP_DIR"
