import Foundation
import RealityKit
import UIKit
import CoreGraphics
import Metal
import AbloxCore

/// Pictures the engine paints for itself: the patterns of the natural
/// materials (wood grain, bricks, grass…), the sky, and the pictures a world
/// carries for its blocks.
///
/// Patterns are grey, so the block's own colour tints them — a red brick
/// wall and a white one share one texture. Everything is made once and kept.
enum SurfaceTextures {

    private static var patterns: [SurfacePattern: TextureResource] = [:]
    private static var pictures: [UUID: (data: Data, texture: TextureResource)] = [:]
    private static let lock = NSLock()

    /// Repeats rather than stretching at the edges.
    static var repeatingSampler: MaterialParameters.Texture.Sampler {
        let descriptor = MTLSamplerDescriptor()
        descriptor.sAddressMode = .repeat
        descriptor.tAddressMode = .repeat
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.mipFilter = .linear
        return MaterialParameters.Texture.Sampler(descriptor)
    }

    /// A sine wave across `over` points, `cycles` times, moved by `shift`.
    /// A function of its own so the drawing code stays quick to compile.
    private static func wave(_ x: CGFloat, over length: CGFloat, cycles: CGFloat, shift: CGFloat) -> CGFloat {
        let turns: CGFloat = x / length * cycles
        let angle: CGFloat = turns * CGFloat.pi + shift
        return sin(angle)
    }

    // MARK: Meaning marks

    private static var marks: [MeaningMark: TextureResource] = [:]

    /// Stripes for danger, checks for a goal: dark lines over white, so the
    /// part's own colour still shows through the tint.
    static func texture(for mark: MeaningMark) -> TextureResource? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = marks[mark] { return cached }
        let size: CGFloat = 128
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
            let cg = context.cgContext
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
            cg.setFillColor(UIColor(white: 0.12, alpha: 1).cgColor)
            switch mark {
            case .danger:
                // Two diagonal bands that meet at the edges, so the stripes
                // run on unbroken from one tile into the next.
                for start in stride(from: -size, to: size * 2, by: size / 2) {
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: start, y: 0))
                    path.addLine(to: CGPoint(x: start + size / 4, y: 0))
                    path.addLine(to: CGPoint(x: start + size / 4 - size, y: size))
                    path.addLine(to: CGPoint(x: start - size, y: size))
                    path.closeSubpath()
                    cg.addPath(path)
                }
                cg.fillPath()
            case .goal:
                let cell = size / 4
                for row in 0..<4 {
                    for column in 0..<4 where (row + column) % 2 == 0 {
                        cg.fill(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                    }
                }
            }
        }
        guard let cgImage = image.cgImage,
              let texture = try? TextureResource.generate(from: cgImage, options: .init(semantic: .color)) else { return nil }
        marks[mark] = texture
        return texture
    }

    // MARK: Material patterns

    static func texture(for pattern: SurfacePattern) -> TextureResource? {
        guard pattern != .none else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let cached = patterns[pattern] { return cached }
        guard let image = draw(pattern),
              let texture = try? TextureResource.generate(from: image, options: .init(semantic: .color)) else { return nil }
        patterns[pattern] = texture
        return texture
    }

    /// Patterns are laid out on a 128-point square and painted at twice
    /// that (256 pixels), so lines stay sharp close up and there is room
    /// for finer detail: wood fibres, chipped bricks, worn stone (suggestion
    /// box, 2026-11-23: "make every block more finely made").
    static let patternPoints: CGFloat = 128
    static let patternPixels = 256

    private static func draw(_ pattern: SurfacePattern) -> CGImage? {
        let size = patternPixels
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return format
        }())
        // The same pattern on every iPad, every time.
        var random = SeededRandom(seed: UInt64(pattern.rawValue.unicodeScalars.reduce(7) { $0 &* 31 &+ UInt64($1.value) }))
        let image = renderer.image { context in
            let cg = context.cgContext
            let scale = CGFloat(size) / patternPoints
            cg.scaleBy(x: scale, y: scale)
            paint(pattern, in: cg, random: &random)
        }
        return image.cgImage
    }

    private static func grey(_ value: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        UIColor(white: value, alpha: alpha).cgColor
    }

    private static func point(_ random: inout SeededRandom) -> CGPoint {
        CGPoint(x: CGFloat(random.next(in: 0...128)), y: CGFloat(random.next(in: 0...128)))
    }

    // One function per pattern, so the compiler checks them one at a time.
    private static func paint(_ pattern: SurfacePattern, in cg: CGContext, random: inout SeededRandom) {
        let full = CGRect(x: 0, y: 0, width: patternPoints, height: patternPoints)
        switch pattern {
        case .none:
            cg.setFillColor(grey(1))
            cg.fill(full)
        case .grain: paintGrain(cg, full, &random)
        case .speckle: paintSpeckle(cg, full, &random)
        case .bricks: paintBricks(cg, full, &random)
        case .blades: paintBlades(cg, full, &random)
        case .cracks: paintCracks(cg, full, &random)
        case .ripples: paintRipples(cg, full, &random)
        case .pebbles: paintPebbles(cg, full, &random)
        case .brushed: paintBrushed(cg, full, &random)
        case .shine: paintShine(cg, full, &random)
        case .weave: paintWeave(cg, full, &random)
        case .tubes: paintTubes(cg, full, &random)
        }
    }

    private static func paintGrain(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.93))
        cg.fill(full)
        // Fine fibres between the rings, one pixel wide.
        for _ in 0..<60 {
            let y = CGFloat(random.next(in: 0...128))
            cg.setStrokeColor(grey(0.82 + CGFloat(random.next(in: 0...0.08)), 0.6))
            cg.setLineWidth(0.5)
            let x = CGFloat(random.next(in: 0...100))
            cg.move(to: CGPoint(x: x, y: y))
            cg.addLine(to: CGPoint(x: x + CGFloat(random.next(in: 10...40)), y: y + CGFloat(random.next(in: -0.6...0.6))))
            cg.strokePath()
        }
        // Long wavy lines along the board, and a knot.
        for line in 0..<18 {
            let y = CGFloat(line) * 7.1 + CGFloat(random.next(in: 0...3))
            cg.setStrokeColor(grey(0.72 + CGFloat(random.next(in: 0...0.12)), 0.9))
            cg.setLineWidth(CGFloat(random.next(in: 0.8...2.2)))
            cg.move(to: CGPoint(x: 0, y: y))
            var x: CGFloat = 0
            while x < 128 {
                x += 16
                cg.addLine(to: CGPoint(x: x, y: y + CGFloat(random.next(in: -1.6...1.6))))
            }
            cg.strokePath()
        }
        // Rings round the knot.
        for ring in 0..<3 {
            let grow = CGFloat(ring) * 4
            cg.setStrokeColor(grey(0.66 + CGFloat(ring) * 0.06))
            cg.setLineWidth(ring == 0 ? 1.5 : 0.7)
            cg.strokeEllipse(in: CGRect(x: 80 - grow, y: 44 - grow / 2, width: 14 + grow * 2, height: 8 + grow))
        }
        // The seam between two planks.
        cg.setFillColor(grey(0.6, 0.8))
        cg.fill(CGRect(x: 0, y: 63.5, width: 128, height: 1))
    }

    private static func paintSpeckle(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.9))
        cg.fill(full)
        // Soft patches of lighter and darker stone under the grit.
        for _ in 0..<14 {
            let spot = point(&random)
            let wide = CGFloat(random.next(in: 14...34))
            cg.setFillColor(grey(CGFloat(random.next(in: 0.8...1)), 0.35))
            cg.fillEllipse(in: CGRect(x: spot.x - wide / 2, y: spot.y - wide / 3, width: wide, height: wide * 0.66))
        }
        for _ in 0..<420 {
            let dot = CGFloat(random.next(in: 1...3.5))
            let spot = point(&random)
            cg.setFillColor(grey(CGFloat(random.next(in: 0.62...1)), 0.8))
            cg.fillEllipse(in: CGRect(x: spot.x, y: spot.y, width: dot, height: dot))
        }
        // Fine grit, a pixel each.
        for _ in 0..<500 {
            let spot = point(&random)
            cg.setFillColor(grey(CGFloat(random.next(in: 0.55...0.85)), 0.7))
            cg.fill(CGRect(x: spot.x, y: spot.y, width: 0.5, height: 0.5))
        }
    }

    private static func paintBricks(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.62))
        cg.fill(full)
        let rows = 8
        let height: CGFloat = 128 / CGFloat(rows)
        for row in 0..<rows {
            let shift: CGFloat = row % 2 == 0 ? 0 : 16
            var x = -32 + shift
            while x < 128 {
                let brick = CGRect(x: x + 1.5, y: CGFloat(row) * height + 1.5, width: 32 - 3, height: height - 3)
                cg.setFillColor(grey(0.86 + CGFloat(random.next(in: -0.06...0.08))))
                cg.fill(brick)
                // Light along the top, shade along the bottom: each brick
                // stands out of the mortar.
                cg.setFillColor(grey(1, 0.35))
                cg.fill(CGRect(x: brick.minX, y: brick.minY, width: brick.width, height: 1))
                cg.setFillColor(grey(0.5, 0.35))
                cg.fill(CGRect(x: brick.minX, y: brick.maxY - 1, width: brick.width, height: 1))
                // A few pits in the clay.
                for _ in 0..<3 {
                    cg.setFillColor(grey(0.7, 0.6))
                    let pit = CGFloat(random.next(in: 0.6...1.4))
                    cg.fillEllipse(in: CGRect(x: brick.minX + CGFloat(random.next(in: 2...26)),
                                              y: brick.minY + CGFloat(random.next(in: 2...10)), width: pit, height: pit))
                }
                x += 32
            }
        }
    }

    private static func paintBlades(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.82))
        cg.fill(full)
        // Darker earth between the tufts.
        for _ in 0..<40 {
            let spot = point(&random)
            cg.setFillColor(grey(0.7, 0.35))
            cg.fillEllipse(in: CGRect(x: spot.x, y: spot.y, width: 6, height: 3))
        }
        for _ in 0..<520 {
            let spot = point(&random)
            cg.setStrokeColor(grey(CGFloat(random.next(in: 0.7...1)), 0.9))
            cg.setLineWidth(1.2)
            cg.move(to: spot)
            cg.addLine(to: CGPoint(x: spot.x + CGFloat(random.next(in: -2...2)), y: spot.y - CGFloat(random.next(in: 3...7))))
            cg.strokePath()
        }
        // Thin blades in front.
        for _ in 0..<300 {
            let spot = point(&random)
            cg.setStrokeColor(grey(CGFloat(random.next(in: 0.85...1)), 0.9))
            cg.setLineWidth(0.5)
            cg.move(to: spot)
            cg.addLine(to: CGPoint(x: spot.x + CGFloat(random.next(in: -1.5...1.5)), y: spot.y - CGFloat(random.next(in: 2...5))))
            cg.strokePath()
        }
    }

    private static func paintCracks(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.97))
        cg.fill(full)
        // Tiny bubbles caught in the ice.
        for _ in 0..<40 {
            let spot = point(&random)
            let size = CGFloat(random.next(in: 0.8...2.4))
            cg.setStrokeColor(grey(0.86, 0.8))
            cg.setLineWidth(0.5)
            cg.strokeEllipse(in: CGRect(x: spot.x, y: spot.y, width: size, height: size))
        }
        cg.setStrokeColor(grey(0.8, 0.9))
        cg.setLineWidth(1)
        for _ in 0..<7 {
            var spot = point(&random)
            cg.move(to: spot)
            for _ in 0..<5 {
                spot.x += CGFloat(random.next(in: -18...18))
                spot.y += CGFloat(random.next(in: -18...18))
                cg.addLine(to: spot)
            }
            cg.strokePath()
        }
    }

    private static func paintRipples(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.9))
        cg.fill(full)
        for line in 0..<14 {
            let y = CGFloat(line) * 9.3
            cg.setStrokeColor(grey(1, 0.8))
            cg.setLineWidth(2)
            cg.move(to: CGPoint(x: 0, y: y))
            var x: CGFloat = 0
            while x <= 128 {
                cg.addLine(to: CGPoint(x: x, y: y + wave(x, over: 128, cycles: 4, shift: CGFloat(line)) * 2.5))
                x += 4
            }
            cg.strokePath()
        }
        // Glints of light on the water.
        for _ in 0..<30 {
            let spot = point(&random)
            cg.setFillColor(grey(1, 0.9))
            cg.fill(CGRect(x: spot.x, y: spot.y, width: CGFloat(random.next(in: 1.5...4)), height: 0.5))
        }
    }

    /// Plastic: smooth, with the faint dimples of a moulded toy brick.
    private static func paintPebbles(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.96))
        cg.fill(full)
        for _ in 0..<260 {
            let spot = point(&random)
            let size = CGFloat(random.next(in: 0.8...2))
            cg.setFillColor(grey(CGFloat(random.next(in: 0.88...0.93)), 0.8))
            cg.fillEllipse(in: CGRect(x: spot.x, y: spot.y, width: size, height: size))
        }
        // A light rim where the tiles meet, like the edge of a moulding.
        cg.setFillColor(grey(1))
        cg.fill(CGRect(x: 0, y: 0, width: 128, height: 1))
        cg.fill(CGRect(x: 0, y: 0, width: 1, height: 128))
        cg.setFillColor(grey(0.86))
        cg.fill(CGRect(x: 0, y: 127, width: 128, height: 1))
        cg.fill(CGRect(x: 127, y: 0, width: 1, height: 128))
    }

    /// Metal: brushed lines, a panel seam and four rivets.
    private static func paintBrushed(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.9))
        cg.fill(full)
        for _ in 0..<160 {
            let y = CGFloat(random.next(in: 0...128))
            cg.setFillColor(grey(CGFloat(random.next(in: 0.8...1)), 0.7))
            cg.fill(CGRect(x: 0, y: y, width: 128, height: 0.5))
        }
        cg.setFillColor(grey(0.62))
        cg.fill(CGRect(x: 0, y: 0, width: 128, height: 1))
        cg.fill(CGRect(x: 0, y: 0, width: 1, height: 128))
        cg.setFillColor(grey(1))
        cg.fill(CGRect(x: 0, y: 1, width: 128, height: 0.5))
        for corner in [CGPoint(x: 6, y: 6), CGPoint(x: 118, y: 6), CGPoint(x: 6, y: 118), CGPoint(x: 118, y: 118)] {
            cg.setFillColor(grey(0.68))
            cg.fillEllipse(in: CGRect(x: corner.x, y: corner.y, width: 4, height: 4))
            cg.setFillColor(grey(1))
            cg.fillEllipse(in: CGRect(x: corner.x + 0.8, y: corner.y + 0.8, width: 1.6, height: 1.6))
        }
    }

    /// Glass: two streaks of shine across the pane and a thin frame.
    private static func paintShine(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.88))
        cg.fill(full)
        for (start, width) in [(CGFloat(20), CGFloat(10)), (CGFloat(38), CGFloat(4))] {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: start, y: 128))
            path.addLine(to: CGPoint(x: start + width, y: 128))
            path.addLine(to: CGPoint(x: start + width + 40, y: 0))
            path.addLine(to: CGPoint(x: start + 40, y: 0))
            path.closeSubpath()
            cg.addPath(path)
            cg.setFillColor(grey(1, 0.9))
            cg.fillPath()
        }
        cg.setStrokeColor(grey(0.7))
        cg.setLineWidth(2)
        cg.stroke(full.insetBy(dx: 1, dy: 1))
    }

    /// Matte: a soft cloth weave.
    private static func paintWeave(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.92))
        cg.fill(full)
        let step: CGFloat = 4
        var row: CGFloat = 0
        while row < 128 {
            var column: CGFloat = 0
            while column < 128 {
                let across = Int(row / step + column / step) % 2 == 0
                cg.setFillColor(grey(across ? 0.86 : 0.97, 0.9))
                cg.fill(CGRect(x: column + 0.25, y: row + 0.25, width: step - 0.5, height: step - 0.5))
                column += step
            }
            row += step
        }
        for _ in 0..<80 {
            let spot = point(&random)
            cg.setFillColor(grey(0.8, 0.5))
            cg.fill(CGRect(x: spot.x, y: spot.y, width: 0.5, height: 0.5))
        }
    }

    /// Neon: glowing tubes, brightest in the middle.
    private static func paintTubes(_ cg: CGContext, _ full: CGRect, _ random: inout SeededRandom) {
        cg.setFillColor(grey(0.6))
        cg.fill(full)
        for tube in 0..<4 {
            let y = CGFloat(tube) * 32 + 8
            cg.setFillColor(grey(0.8))
            cg.fill(CGRect(x: 0, y: y, width: 128, height: 16))
            cg.setFillColor(grey(0.92))
            cg.fill(CGRect(x: 0, y: y + 4, width: 128, height: 8))
            cg.setFillColor(grey(1))
            cg.fill(CGRect(x: 0, y: y + 6.5, width: 128, height: 3))
        }
    }

    // MARK: Pictures from the world

    static func texture(for picture: WorldImage) -> TextureResource? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = pictures[picture.id], cached.data == picture.data { return cached.texture }
        guard picture.isAcceptable, let image = UIImage(data: picture.data)?.cgImage,
              let texture = try? TextureResource.generate(from: image, options: .init(semantic: .color)) else { return nil }
        if pictures.count > 64 { pictures.removeAll() }
        pictures[picture.id] = (picture.data, texture)
        return texture
    }

    // MARK: The sky

    /// The inside of the sky: the top of the picture is straight up, the
    /// middle the horizon. Decorated by style; `night` (0 to 1) brings the
    /// stars out.
    static func sky(style: SkyStyle, top: ColorRGBA, bottom: ColorRGBA, night: Float) -> TextureResource? {
        let size = CGSize(width: 512, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            drawSky(in: context.cgContext, size: size, style: style, top: top, bottom: bottom, night: night)
        }
        guard let cgImage = image.cgImage else { return nil }
        return try? TextureResource.generate(from: cgImage, options: .init(semantic: .color))
    }

    // Each layer of the sky is its own function, so the compiler checks
    // them one at a time; as one closure this was among the slowest things
    // in the app to compile.
    private static func drawSky(in cg: CGContext, size: CGSize, style: SkyStyle, top: ColorRGBA, bottom: ColorRGBA, night: Float) {
        var random = SeededRandom(seed: 42)
        let horizon: CGFloat = size.height / 2
        // Top colour overhead, bottom colour at the horizon and below.
        let colors = [skyColor(top).cgColor, skyColor(bottom).cgColor, skyColor(bottom).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
            cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }

        let stars: Float
        switch style {
        case .space: stars = 1
        case .stars: stars = max(0.55, night)
        default: stars = night
        }
        if stars > 0.05 {
            drawStars(in: cg, amount: stars, style: style, horizon: horizon, width: size.width, random: &random)
        }

        switch style {
        case .gradient, .stars:
            break
        case .clouds:
            drawClouds(in: cg, horizon: horizon, width: size.width, night: night, random: &random)
        case .sunset:
            drawSunset(in: cg, horizon: horizon)
        case .aurora:
            drawAurora(in: cg, horizon: horizon, width: size.width)
        case .space:
            drawPlanet(in: cg, horizon: horizon)
        }
    }

    private static func skyColor(_ color: ColorRGBA) -> UIColor {
        UIColor(red: CGFloat(color.r), green: CGFloat(color.g), blue: CGFloat(color.b), alpha: 1)
    }

    private static func drawStars(in cg: CGContext, amount: Float, style: SkyStyle, horizon: CGFloat, width: CGFloat, random: inout SeededRandom) {
        let count: Int = style == .space ? 900 : 420
        let biggest: Double = style == .space ? 2.6 : 1.9
        let lowest: Double = Double(horizon) * 0.96
        let widest: Double = Double(width)
        let strength: CGFloat = CGFloat(amount)
        for _ in 0..<count {
            let size = CGFloat(random.next(in: 0.6...biggest))
            let y = CGFloat(random.next(in: 0...lowest))
            let x = CGFloat(random.next(in: 0...widest))
            let brightness = CGFloat(random.next(in: 0.35...1))
            cg.setFillColor(UIColor(white: 1, alpha: strength * brightness).cgColor)
            cg.fillEllipse(in: CGRect(x: x, y: y, width: size, height: size))
        }
    }

    private static func drawClouds(in cg: CGContext, horizon: CGFloat, width: CGFloat, night: Float, random: inout SeededRandom) {
        let widest: Double = Double(width)
        let low: Double = Double(horizon) * 0.35
        let high: Double = Double(horizon) * 0.92
        let fade: Float = 0.55 * (1 - night * 0.6)
        let alpha = CGFloat(fade)
        for _ in 0..<26 {
            let x = CGFloat(random.next(in: 0...widest))
            let y = CGFloat(random.next(in: low...high))
            let w = CGFloat(random.next(in: 40...110))
            cg.setFillColor(UIColor(white: 1, alpha: alpha).cgColor)
            for puff in 0..<4 {
                let along: CGFloat = x + CGFloat(puff) * w * 0.22
                let lift: CGFloat = CGFloat(puff % 2) * 5
                cg.fillEllipse(in: CGRect(x: along, y: y - lift, width: w * 0.5, height: w * 0.18))
            }
        }
    }

    private static func drawSunset(in cg: CGContext, horizon: CGFloat) {
        let warm = [UIColor(red: 1, green: 0.55, blue: 0.25, alpha: 0).cgColor,
                    UIColor(red: 1, green: 0.5, blue: 0.3, alpha: 0.75).cgColor,
                    UIColor(red: 1, green: 0.82, blue: 0.45, alpha: 0.9).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: warm, locations: [0, 0.7, 1]) {
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: horizon * 0.45), end: CGPoint(x: 0, y: horizon), options: [])
        }
        cg.setFillColor(UIColor(red: 1, green: 0.9, blue: 0.6, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: 120, y: horizon - 26, width: 40, height: 40))
    }

    private static func drawAurora(in cg: CGContext, horizon: CGFloat, width: CGFloat) {
        let violet = UIColor(red: 0.6, green: 0.35, blue: 1, alpha: 0.35)
        let green = UIColor(red: 0.3, green: 1, blue: 0.6, alpha: 0.4)
        for band in 0..<3 {
            let shift = CGFloat(band)
            cg.setStrokeColor((band == 1 ? violet : green).cgColor)
            cg.setLineWidth(CGFloat(14 - band * 3))
            let base: CGFloat = horizon * (0.35 + shift * 0.12)
            cg.move(to: CGPoint(x: 0, y: base))
            var x: CGFloat = 0
            while x <= width {
                let y: CGFloat = base + wave(x, over: width, cycles: 6, shift: shift) * 12
                cg.addLine(to: CGPoint(x: x, y: y))
                x += 8
            }
            cg.strokePath()
        }
    }

    /// A planet, low in the sky.
    private static func drawPlanet(in cg: CGContext, horizon: CGFloat) {
        cg.setFillColor(UIColor(red: 0.55, green: 0.45, blue: 0.9, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: 300, y: horizon * 0.4, width: 60, height: 60))
        cg.setStrokeColor(UIColor(red: 0.85, green: 0.8, blue: 1, alpha: 0.8).cgColor)
        cg.setLineWidth(3)
        cg.strokeEllipse(in: CGRect(x: 284, y: horizon * 0.4 + 24, width: 92, height: 14))
    }
}

/// A small repeatable random number maker, so a pattern is the same each
/// time it is drawn.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func nextUInt() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        let unit = Double(nextUInt() >> 11) / Double(1 << 53)
        return range.lowerBound + (range.upperBound - range.lowerBound) * unit
    }
}
