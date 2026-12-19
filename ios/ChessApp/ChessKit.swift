import SceneKit
import SwiftUI
import UIKit

/// Square names: file 0...7 is a...h, rank 0...7 is 1...8.
enum Sq {
    static let files: [Character] = Array("abcdefgh")

    static func name(file: Int, rank: Int) -> String { "\(files[file])\(rank + 1)" }

    static func coords(_ s: String) -> (file: Int, rank: Int)? {
        guard s.count == 2,
              let f = files.firstIndex(of: s.first!),
              let r = Int(String(s.last!)), (1...8).contains(r) else { return nil }
        return (f, r - 1)
    }

    static var all: [String] {
        var out: [String] = []
        for r in 0..<8 { for f in 0..<8 { out.append(name(file: f, rank: r)) } }
        return out
    }
}

/// Piece placement parsed from a FEN. Uppercase is white.
struct BoardPosition: Equatable {
    var pieces: [String: Character] = [:]

    init(fen: String) {
        let placement = fen.split(separator: " ").first.map(String.init) ?? ""
        var rank = 7
        var file = 0
        for ch in placement {
            if ch == "/" {
                rank -= 1
                file = 0
            } else if let n = ch.wholeNumberValue {
                file += n
            } else if file < 8, rank >= 0 {
                pieces[Sq.name(file: file, rank: rank)] = ch
                file += 1
            }
        }
    }

    func kingSquare(white: Bool) -> String? {
        pieces.first { $0.value == (white ? "K" : "k") }?.key
    }

    /// Pieces each side has taken, and white's material lead in pawns.
    func captured() -> (byWhite: [Character], byBlack: [Character], lead: Int) {
        let start: [Character: Int] = ["q": 1, "r": 2, "b": 2, "n": 2, "p": 8]
        let value: [Character: Int] = ["q": 9, "r": 5, "b": 3, "n": 3, "p": 1]
        var counts: [Character: Int] = [:]
        for p in pieces.values { counts[p, default: 0] += 1 }
        var byWhite: [Character] = []
        var byBlack: [Character] = []
        var lead = 0
        for t in ["q", "r", "b", "n", "p"] as [Character] {
            let up = Character(t.uppercased())
            let whiteLeft = counts[up] ?? 0
            let blackLeft = counts[t] ?? 0
            lead += (whiteLeft - blackLeft) * (value[t] ?? 0)
            byWhite += Array(repeating: t, count: max(0, start[t]! - blackLeft))
            byBlack += Array(repeating: up, count: max(0, start[t]! - whiteLeft))
        }
        return (byWhite, byBlack, lead)
    }

    static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    static let start = BoardPosition(fen: startFEN)
}

/// 2D pieces are pictures of the 3D pieces, rendered once from the side.
/// Both boards therefore use the same Staunton-style set.
@MainActor
enum PieceSprites {
    private static var cache: [Character: UIImage] = [:]

    static func image(_ piece: Character) -> UIImage {
        if let img = cache[piece] { return img }
        renderAll()
        return cache[piece] ?? UIImage()
    }

    static func renderAll() {
        guard cache.isEmpty else { return }
        let (scene, renderer) = studio()
        var raws: [(Character, CGImage)] = []
        var union = CGRect.null
        for p in Array("KQRBNPkqrbnp") {
            let n = PieceFactory.make(p, knightYaw: .pi / 7)
            scene.rootNode.addChildNode(n)
            let raw = renderer.snapshot(atTime: 0, with: CGSize(width: 400, height: 400), antialiasingMode: .multisampling4X)
            n.removeFromParentNode()
            guard let cg = raw.cgImage else { continue }
            raws.append((p, cg))
            if let b = alphaBounds(cg) { union = union.union(b) }
        }
        guard !union.isNull else { return }
        // Every piece is cut to the same frame, so a king stays taller than a pawn,
        // then placed in a square tile standing on a common baseline.
        let side = (union.height / 0.9).rounded(.up)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        for (p, cg) in raws {
            guard let cut = cg.cropping(to: union) else { continue }
            let tile = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
                let rect = CGRect(x: (side - union.width) / 2, y: side * 0.955 - union.height,
                                  width: union.width, height: union.height)
                UIImage(cgImage: cut).draw(in: rect)
            }
            cache[p] = outlined(tile, white: p.isUppercase)
        }
    }

    /// The lit, transparent scene the pieces are photographed in (also used for logo drafts).
    static func studio() -> (SCNScene, SCNRenderer) {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = PieceFactory.environmentImage()
        scene.lightingEnvironment.intensity = 0.6

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light!.type = .ambient
        ambient.light!.intensity = 180
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        key.light = SCNLight()
        key.light!.type = .directional
        key.light!.intensity = 900
        key.eulerAngles = SCNVector3(-0.55, -0.6, 0)
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light!.type = .directional
        rim.light!.intensity = 500
        rim.eulerAngles = SCNVector3(-0.3, 2.6, 0)
        scene.rootNode.addChildNode(rim)

        let cam = SCNCamera()
        cam.usesOrthographicProjection = true
        // Wide enough that no piece touches the frame; trimmed afterwards.
        cam.orthographicScale = 0.95
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = SCNVector3(0, 1.22, 4)
        camNode.look(at: SCNVector3(0, 0.67, 0))
        scene.rootNode.addChildNode(camNode)

        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = camNode
        return (scene, renderer)
    }

    /// Pixel rectangle (top-left origin) that holds every visible pixel.
    static func alphaBounds(_ cg: CGImage) -> CGRect? {
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let found: CGRect? = data.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let px = buf.bindMemory(to: UInt8.self)
            var minX = w, minY = h, maxX = -1, maxY = -1
            for y in 0..<h {
                for x in 0..<w where px[(y * w + x) * 4 + 3] > 10 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
            }
            guard maxX >= minX else { return nil }
            return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        }
        return found
    }

    /// Draw a thin dark edge around the piece so it reads on light and dark squares.
    private static func outlined(_ img: UIImage, white: Bool) -> UIImage {
        let size = img.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = img.scale
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            let edge = UIColor(hex: 0x1A1714, alpha: white ? 0.85 : 0.6)
            let tinted = img.withTintColor(edge, renderingMode: .alwaysOriginal)
            let r: CGFloat = size.width * 0.009
            for i in 0..<12 {
                let a = CGFloat(i) / 12 * 2 * .pi
                tinted.draw(in: rect.offsetBy(dx: cos(a) * r, dy: sin(a) * r))
            }
            img.draw(in: rect)
        }
    }
}

struct PieceView: View {
    let piece: Character
    let size: CGFloat

    var body: some View {
        Image(uiImage: PieceSprites.image(piece))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Gives every piece a stable identity across positions, so boards can animate
/// a move as a slide instead of redrawing the whole position.
struct TrackedPiece: Identifiable, Equatable {
    let id: Int
    var piece: Character
    var square: String
}

struct PieceTracker {
    private(set) var pieces: [TrackedPiece] = []
    private var nextId = 0

    mutating func update(_ position: BoardPosition, lastFrom: String?, lastTo: String?) {
        var old: [String: TrackedPiece] = [:]
        for p in pieces { old[p.square] = p }
        var result: [TrackedPiece] = []
        var placed = Set<String>()

        // 1. The piece that just moved keeps its id (also through promotion).
        if let from = lastFrom, let to = lastTo, let mover = old[from],
           let now = position.pieces[to], position.pieces[from] == nil {
            result.append(TrackedPiece(id: mover.id, piece: now, square: to))
            placed.insert(to)
            old[from] = nil
            old[to] = nil
        }
        // 2. Pieces still on their square keep their id.
        for (sq, piece) in position.pieces where !placed.contains(sq) {
            if let o = old[sq], o.piece == piece {
                result.append(TrackedPiece(id: o.id, piece: piece, square: sq))
                placed.insert(sq)
                old[sq] = nil
            }
        }
        // 3. Other moved pieces (a castling rook) reuse a vacated piece of the same kind.
        for (sq, piece) in position.pieces.sorted(by: { $0.key < $1.key }) where !placed.contains(sq) {
            if let hit = old.first(where: { $0.value.piece == piece && position.pieces[$0.key] == nil }) {
                result.append(TrackedPiece(id: hit.value.id, piece: piece, square: sq))
                old[hit.key] = nil
            } else {
                result.append(TrackedPiece(id: nextId, piece: piece, square: sq))
                nextId += 1
            }
            placed.insert(sq)
        }
        pieces = result.sorted { $0.id < $1.id }
    }
}

/// Everything a board (2D or 3D) needs to draw one frame.
struct BoardInput: Equatable {
    var fen: String
    var version: Int
    var flipped: Bool
    var lastFrom: String?
    var lastTo: String?
    var selected: String?
    var targets: [String]
    var checkSquare: String?
    var pendingFrom: String?
    var pendingTo: String?
    var theme: BoardTheme
    var showCoords: Bool
}

func formatClock(_ ms: Double) -> String {
    let ms = max(0, ms)
    if ms < 20_000 {
        let tenths = Int(ms / 100)
        return String(format: "0:%02d.%d", tenths / 10, tenths % 10)
    }
    let s = Int(ceil(ms / 1000))
    return String(format: "%d:%02d", s / 60, s % 60)
}
