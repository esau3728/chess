#if DEBUG
import SceneKit
import UIKit

/// Development only: draws logo drafts from our own piece models and saves them
/// to the app's Documents/logos folder (launch argument -renderLogos YES).
@MainActor
enum LogoLab {
    struct Draft {
        let name: String
        let piece: Character
        let yaw: Float // only matters for the knight
        var mirrored = false
    }

    static let walnutTop: UInt32 = 0x9C6A44
    static let walnutBottom: UInt32 = 0x6E4429
    static let cream: UInt32 = 0xF4EADB
    static let stoneTop: UInt32 = 0x2E2926
    static let stoneBottom: UInt32 = 0x0C0A09

    static func run(drafts: [Draft]) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("logos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var tiles: [(String, UIImage)] = []
        for (style, flat) in [("flat", true), ("lit", false)] {
            for (i, d) in drafts.enumerated() {
                guard var cut = cutout(d.piece, yaw: d.yaw) else { continue }
                if d.mirrored, let cg = cut.cgImage { cut = UIImage(cgImage: cg, scale: 1, orientation: .upMirrored) }
                let img = icon(cut, flat: flat)
                let label = "\(flat ? "A" : "B")\(i + 1) \(d.name)"
                try? img.pngData()?.write(to: dir.appendingPathComponent("\(style)-\(i + 1)-\(d.name.lowercased()).png"))
                tiles.append((label, img))
            }
        }
        try? sheet(tiles, columns: drafts.count).pngData()?.write(to: dir.appendingPathComponent("sheet.png"))
    }

    /// The piece photographed large and trimmed to its visible pixels.
    static func cutout(_ piece: Character, yaw: Float) -> UIImage? {
        let (scene, renderer) = PieceSprites.studio()
        let n = PieceFactory.make(piece, knightYaw: yaw)
        scene.rootNode.addChildNode(n)
        let raw = renderer.snapshot(atTime: 0, with: CGSize(width: 1400, height: 1400), antialiasingMode: .multisampling4X)
        guard let cg = raw.cgImage, let b = PieceSprites.alphaBounds(cg), let cut = cg.cropping(to: b) else { return nil }
        return UIImage(cgImage: cut)
    }

    /// A square 1024 icon: flat cream shape on walnut, or the lit piece on dark stone.
    static func icon(_ cut: UIImage, flat: Bool, size: CGFloat = 1024) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let c = ctx.cgContext
            let top = UIColor(hex: flat ? walnutTop : stoneTop).cgColor
            let bottom = UIColor(hex: flat ? walnutBottom : stoneBottom).cgColor
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top, bottom] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size), options: [])

            let h = size * 0.64
            let w = cut.size.width * h / cut.size.height
            let rect = CGRect(x: (size - w) / 2, y: (size - h) / 2 + size * 0.015, width: w, height: h)
            if flat {
                cut.withTintColor(UIColor(hex: cream), renderingMode: .alwaysOriginal).draw(in: rect)
            } else {
                c.setShadow(offset: CGSize(width: 0, height: size * 0.02), blur: size * 0.05,
                            color: UIColor.black.withAlphaComponent(0.55).cgColor)
                cut.draw(in: rect)
            }
        }
    }

    /// All drafts on one page, with iPhone-style rounded corners and a label under each.
    static func sheet(_ tiles: [(String, UIImage)], columns: Int) -> UIImage {
        let tile: CGFloat = 300, gap: CGFloat = 40, labelH: CGFloat = 56
        let rows = Int(ceil(Double(tiles.count) / Double(columns)))
        let size = CGSize(width: gap + CGFloat(columns) * (tile + gap),
                          height: gap + CGFloat(rows) * (tile + labelH + gap))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor(hex: 0x1C1917).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "Geist-Medium", size: 30) ?? UIFont.systemFont(ofSize: 30, weight: .medium),
                .foregroundColor: UIColor(hex: 0xE7E5E4),
            ]
            for (i, t) in tiles.enumerated() {
                let x = gap + CGFloat(i % columns) * (tile + gap)
                let y = gap + CGFloat(i / columns) * (tile + labelH + gap)
                let r = CGRect(x: x, y: y, width: tile, height: tile)
                UIBezierPath(roundedRect: r, cornerRadius: tile * 0.2237).addClip()
                t.1.draw(in: r)
                UIGraphicsGetCurrentContext()?.resetClip()
                let text = t.0 as NSString
                let ts = text.size(withAttributes: attrs)
                text.draw(at: CGPoint(x: x + (tile - ts.width) / 2, y: y + tile + 12), withAttributes: attrs)
            }
        }
    }
}
#endif
