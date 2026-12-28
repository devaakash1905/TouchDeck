import Foundation
import CoreGraphics

// MARK: - $1 Unistroke Shape Recognizer
// Based on Wobbrock, Wilson, Li (UIST 2007) with directional swipe detection.

public struct RecognitionMatch {
    public let template: GestureTemplate
    public let score: Double
}

public enum ShapeRecognizer {
    private static let numPoints = 64
    private static let squareSize: Double = 250.0
    private static let angleRange: Double = 45.0 * .pi / 180.0
    private static let anglePrecision: Double = 2.0 * .pi / 180.0
    private static let phi: Double = 0.5 * (-1.0 + sqrt(5.0))
    private static let diagonal: Double = sqrt(squareSize * squareSize + squareSize * squareSize)
    private static let halfDiagonal: Double = 0.5 * diagonal

    /// Recognizes a stroke in trackpad normalized coordinates (y increases upward).
    public static func recognize(
        rawPoints: [CGPoint],
        templates: [GestureTemplate],
        threshold: Double
    ) -> RecognitionMatch? {
        guard rawPoints.count >= 4 else { return nil }
        let pathLen = pathLength(rawPoints)
        guard pathLen >= 0.08 else { return nil }

        let enabled = templates.filter { $0.isEnabled && $0.points.count >= 2 }
        guard !enabled.isEmpty else { return nil }

        // Check straight directional swipes first (prevents confusion with rotation-invariant shapes)
        if let swipe = detectStraightSwipe(rawPoints: rawPoints, pathLen: pathLen) {
            if let match = enabled.first(where: { $0.glyph == swipe }) {
                return RecognitionMatch(template: match, score: 0.96)
            }
        }

        // Normalize candidate stroke (rotation-sensitive slightly penalized? We keep modest rotation range)
        let candidate = normalize(rawPoints)
        var bestTemplate: GestureTemplate?
        var bestScore: Double = -1

        for template in enabled {
            // Skip straight swipe templates in rotation-invariant matching
            if ["→", "←", "↑", "↓"].contains(template.glyph) {
                continue
            }
            let tPoints = normalize(template.points.map(\.cgPoint))
            let dist = distanceAtBestAngle(points: candidate, template: tPoints, a: -angleRange, b: angleRange, threshold: anglePrecision)
            let score = max(0, 1.0 - dist / halfDiagonal)
            if score > bestScore {
                bestScore = score
                bestTemplate = template
            }
        }

        guard let winner = bestTemplate, bestScore >= threshold else {
            return nil
        }
        return RecognitionMatch(template: winner, score: bestScore)
    }

    private static func detectStraightSwipe(rawPoints: [CGPoint], pathLen: Double) -> String? {
        guard let first = rawPoints.first, let last = rawPoints.last else { return nil }
        let dx = Double(last.x - first.x)
        let dy = Double(last.y - first.y)
        let chord = hypot(dx, dy)
        guard chord >= 0.16 else { return nil }
        let box = boundingBox(rawPoints)
        let w = Double(box.width)
        let h = Double(box.height)

        // Flat horizontal swipe (robust to slight finger jitter)
        if abs(dx) > abs(dy) * 2.0 && h < max(w * 0.30, 0.06) && (chord / max(pathLen, 1e-6)) >= 0.55 {
            return dx > 0 ? "→" : "←"
        }
        // Steep vertical swipe
        if abs(dy) > abs(dx) * 2.0 && w < max(h * 0.30, 0.06) && (chord / max(pathLen, 1e-6)) >= 0.55 {
            return dy > 0 ? "↑" : "↓"
        }
        return nil
    }

    // MARK: - Normalization Pipeline

    public static func normalize(_ input: [CGPoint]) -> [CGPoint] {
        var pts = resample(input, n: numPoints)
        let radians = indicativeAngle(pts)
        // Mild clamping of indicative angle keeps letters like N, Z, V, C distinguishable from rotated twins
        let clamped = max(-Double.pi / 4, min(Double.pi / 4, radians))
        pts = rotateBy(pts, radians: -clamped)
        pts = scaleToSquare(pts, size: squareSize)
        pts = translateToOrigin(pts)
        return pts
    }

    public static func resampleForPreview(_ input: [CGPoint], count: Int = 48) -> [CodablePoint] {
        guard input.count >= 2 else { return input.map(CodablePoint.init) }
        let pts = resample(input, n: count)
        guard let minX = pts.map(\.x).min(),
              let maxX = pts.map(\.x).max(),
              let minY = pts.map(\.y).min(),
              let maxY = pts.map(\.y).max() else {
            return pts.map(CodablePoint.init)
        }
        let w = max(maxX - minX, 0.001)
        let h = max(maxY - minY, 0.001)
        let scale = max(w, h)
        let ox = (scale - w) / 2
        let oy = (scale - h) / 2
        return pts.map {
            CodablePoint(
                Double(($0.x - minX + ox) / scale),
                Double(($0.y - minY + oy) / scale)
            )
        }
    }

    private static func resample(_ input: [CGPoint], n: Int) -> [CGPoint] {
        guard input.count >= 2 else { return input }
        var pts = input
        let interval = pathLength(pts) / Double(n - 1)
        guard interval > 1e-6 else { return Array(repeating: pts[0], count: n) }

        var accum = 0.0
        var newPoints: [CGPoint] = [pts[0]]
        var i = 1
        while i < pts.count {
            let d = distance(pts[i - 1], pts[i])
            if (accum + d) >= interval && d > 1e-8 {
                let ratio = (interval - accum) / d
                let qx = Double(pts[i - 1].x) + ratio * Double(pts[i].x - pts[i - 1].x)
                let qy = Double(pts[i - 1].y) + ratio * Double(pts[i].y - pts[i - 1].y)
                let q = CGPoint(x: qx, y: qy)
                newPoints.append(q)
                pts.insert(q, at: i)
                accum = 0.0
            } else {
                accum += d
            }
            i += 1
        }
        while newPoints.count < n {
            newPoints.append(pts.last!)
        }
        if newPoints.count > n {
            newPoints = Array(newPoints.prefix(n))
        }
        return newPoints
    }

    private static func indicativeAngle(_ pts: [CGPoint]) -> Double {
        let c = centroid(pts)
        return atan2(Double(c.y - pts[0].y), Double(c.x - pts[0].x))
    }

    private static func rotateBy(_ pts: [CGPoint], radians: Double) -> [CGPoint] {
        let c = centroid(pts)
        let cosA = cos(radians)
        let sinA = sin(radians)
        return pts.map { p in
            let dx = Double(p.x - c.x)
            let dy = Double(p.y - c.y)
            return CGPoint(
                x: dx * cosA - dy * sinA + Double(c.x),
                y: dx * sinA + dy * cosA + Double(c.y)
            )
        }
    }

    private static func scaleToSquare(_ pts: [CGPoint], size: Double) -> [CGPoint] {
        let box = boundingBox(pts)
        let w = max(Double(box.width), 1e-5)
        let h = max(Double(box.height), 1e-5)
        return pts.map { p in
            CGPoint(
                x: Double(p.x) * (size / w),
                y: Double(p.y) * (size / h)
            )
        }
    }

    private static func translateToOrigin(_ pts: [CGPoint]) -> [CGPoint] {
        let c = centroid(pts)
        return pts.map { CGPoint(x: $0.x - c.x, y: $0.y - c.y) }
    }

    private static func distanceAtBestAngle(
        points: [CGPoint],
        template: [CGPoint],
        a initialA: Double,
        b initialB: Double,
        threshold: Double
    ) -> Double {
        var a = initialA
        var b = initialB
        var x1 = phi * a + (1.0 - phi) * b
        var f1 = distanceAtAngle(points: points, template: template, radians: x1)
        var x2 = (1.0 - phi) * a + phi * b
        var f2 = distanceAtAngle(points: points, template: template, radians: x2)

        while abs(b - a) > threshold {
            if f1 < f2 {
                b = x2
                x2 = x1
                f2 = f1
                x1 = phi * a + (1.0 - phi) * b
                f1 = distanceAtAngle(points: points, template: template, radians: x1)
            } else {
                a = x1
                x1 = x2
                f1 = f2
                x2 = (1.0 - phi) * a + phi * b
                f2 = distanceAtAngle(points: points, template: template, radians: x2)
            }
        }
        return min(f1, f2)
    }

    private static func distanceAtAngle(points: [CGPoint], template: [CGPoint], radians: Double) -> Double {
        let rotated = rotateBy(points, radians: radians)
        var sum = 0.0
        let count = min(rotated.count, template.count)
        for i in 0..<count {
            sum += distance(rotated[i], template[i])
        }
        return sum / Double(max(count, 1))
    }

    private static func pathLength(_ pts: [CGPoint]) -> Double {
        guard pts.count >= 2 else { return 0 }
        var total = 0.0
        for i in 1..<pts.count {
            total += distance(pts[i - 1], pts[i])
        }
        return total
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        hypot(Double(b.x - a.x), Double(b.y - a.y))
    }

    private static func centroid(_ pts: [CGPoint]) -> CGPoint {
        var sx = 0.0
        var sy = 0.0
        for p in pts {
            sx += Double(p.x)
            sy += Double(p.y)
        }
        let n = Double(max(pts.count, 1))
        return CGPoint(x: sx / n, y: sy / n)
    }

    private static func boundingBox(_ pts: [CGPoint]) -> CGRect {
        var minX = Double.infinity
        var maxX = -Double.infinity
        var minY = Double.infinity
        var maxY = -Double.infinity
        for p in pts {
            minX = min(minX, Double(p.x))
            maxX = max(maxX, Double(p.x))
            minY = min(minY, Double(p.y))
            maxY = max(maxY, Double(p.y))
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    // MARK: - Default Starter Templates (y increases upward like trackpad!)

    public static func defaultTemplates() -> [GestureTemplate] {
        // Circle (counter-clockwise from top)
        let circlePts: [CGPoint] = (0...24).map { i in
            let t = Double(i) / 24.0 * 2.0 * .pi + .pi / 2
            return CGPoint(x: 0.5 + 0.35 * cos(t), y: 0.5 + 0.35 * sin(t))
        }

        // Letter C (top-right → top-left → bottom-left → bottom-right)
        let cPts: [CGPoint] = (0...20).map { i in
            let t = (Double(i) / 20.0) * (1.5 * .pi) + (.pi * 0.25)
            return CGPoint(x: 0.5 + 0.35 * cos(t), y: 0.5 + 0.35 * sin(t))
        }

        // Letter S (top-right → top-left → center → bottom-right → bottom-left)
        let sPts: [CGPoint] = [
            CGPoint(x: 0.72, y: 0.80), CGPoint(x: 0.50, y: 0.86), CGPoint(x: 0.28, y: 0.78),
            CGPoint(x: 0.26, y: 0.62), CGPoint(x: 0.48, y: 0.52), CGPoint(x: 0.72, y: 0.42),
            CGPoint(x: 0.74, y: 0.24), CGPoint(x: 0.52, y: 0.14), CGPoint(x: 0.26, y: 0.22)
        ]

        // Letter N (bottom-left → top-left → bottom-right → top-right)
        let nPts: [CGPoint] = [
            CGPoint(x: 0.24, y: 0.18), CGPoint(x: 0.24, y: 0.82),
            CGPoint(x: 0.76, y: 0.18), CGPoint(x: 0.76, y: 0.82)
        ]

        // Letter V (top-left → bottom-center → top-right)
        let vPts: [CGPoint] = [
            CGPoint(x: 0.20, y: 0.80), CGPoint(x: 0.50, y: 0.18), CGPoint(x: 0.80, y: 0.80)
        ]

        // Letter W (top-left → bottom-left → mid-top → bottom-right → top-right)
        let wPts: [CGPoint] = [
            CGPoint(x: 0.16, y: 0.82), CGPoint(x: 0.33, y: 0.20),
            CGPoint(x: 0.50, y: 0.58), CGPoint(x: 0.67, y: 0.20), CGPoint(x: 0.84, y: 0.82)
        ]

        // Letter Z (top-left → top-right → bottom-left → bottom-right)
        let zPts: [CGPoint] = [
            CGPoint(x: 0.22, y: 0.80), CGPoint(x: 0.78, y: 0.80),
            CGPoint(x: 0.22, y: 0.20), CGPoint(x: 0.78, y: 0.20)
        ]

        // Letter L (top-left → bottom-left → bottom-right)
        let lPts: [CGPoint] = [
            CGPoint(x: 0.28, y: 0.82), CGPoint(x: 0.28, y: 0.20), CGPoint(x: 0.76, y: 0.20)
        ]

        // Letter M (bottom-left → top-left → mid-bottom → top-right → bottom-right)
        let mPts: [CGPoint] = [
            CGPoint(x: 0.16, y: 0.20), CGPoint(x: 0.22, y: 0.82),
            CGPoint(x: 0.50, y: 0.42), CGPoint(x: 0.78, y: 0.82), CGPoint(x: 0.84, y: 0.20)
        ]

        // Checkmark (left-mid → bottom → top-right)
        let checkPts: [CGPoint] = [
            CGPoint(x: 0.18, y: 0.46), CGPoint(x: 0.40, y: 0.22), CGPoint(x: 0.84, y: 0.78)
        ]

        // Straight swipes
        let rightPts = [CGPoint(x: 0.15, y: 0.50), CGPoint(x: 0.85, y: 0.50)]
        let leftPts = [CGPoint(x: 0.85, y: 0.50), CGPoint(x: 0.15, y: 0.50)]

        return [
            GestureTemplate(name: "Circle", glyph: "○", isBuiltIn: true, points: resampleForPreview(circlePts), action: .builtIn(.playPause)),
            GestureTemplate(name: "Letter C", glyph: "C", isBuiltIn: true, points: resampleForPreview(cPts), action: .openApp("Calculator")),
            GestureTemplate(name: "Letter N", glyph: "N", isBuiltIn: true, points: resampleForPreview(nPts), action: .openApp("Notes")),
            GestureTemplate(name: "Letter S", glyph: "S", isBuiltIn: true, points: resampleForPreview(sPts), action: .openApp("Safari")),
            GestureTemplate(name: "Letter W", glyph: "W", isBuiltIn: true, points: resampleForPreview(wPts), action: .openApp("Weather")),
            GestureTemplate(name: "Letter M", glyph: "M", isBuiltIn: true, points: resampleForPreview(mPts), action: .openApp("Music")),
            GestureTemplate(name: "Letter L", glyph: "L", isBuiltIn: true, points: resampleForPreview(lPts), action: .builtIn(.lockScreen)),
            GestureTemplate(name: "Letter Z", glyph: "Z", isBuiltIn: true, points: resampleForPreview(zPts), action: .builtIn(.screenshotSelection)),
            GestureTemplate(name: "Letter V", glyph: "V", isBuiltIn: true, points: resampleForPreview(vPts), action: .builtIn(.toggleMute)),
            GestureTemplate(name: "Check", glyph: "✓", isBuiltIn: true, points: resampleForPreview(checkPts), action: .builtIn(.toggleDarkMode)),
            GestureTemplate(name: "Swipe Right", glyph: "→", isBuiltIn: true, points: resampleForPreview(rightPts), action: .builtIn(.nextTrack)),
            GestureTemplate(name: "Swipe Left", glyph: "←", isBuiltIn: true, points: resampleForPreview(leftPts), action: .builtIn(.previousTrack))
        ]
    }
}
