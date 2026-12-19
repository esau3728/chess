import SceneKit
import UIKit

/// The chess pieces as turned (lathe) shapes built in code, so the app ships no
/// model files. They are rendered once into the 2D piece images (PieceSprites).
enum PieceFactory {
    static func environmentImage() -> UIImage {
        let size = CGSize(width: 256, height: 128)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(white: 1.0, alpha: 1).cgColor, UIColor(white: 0.55, alpha: 1).cgColor, UIColor(white: 0.12, alpha: 1).cgColor] as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])!
            ctx.cgContext.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
        }
    }

    static func make(_ piece: Character, knightYaw: Float) -> SCNNode {
        let n = build(Character(piece.lowercased()), material(white: piece.isUppercase))
        if Character(piece.lowercased()) == "n" { n.eulerAngles.y = knightYaw }
        let holder = SCNNode()
        holder.addChildNode(n)
        return holder
    }

    private static func material(white: Bool) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: white ? 0xD9CDB6 : 0x2A2420)
        m.roughness.contents = white ? 0.42 : 0.3
        m.metalness.contents = 0.0
        return m
    }

    private static func build(_ type: Character, _ mat: SCNMaterial) -> SCNNode {
        let root = SCNNode()
        func add(_ g: SCNGeometry, _ p: SCNVector3) -> SCNNode {
            g.materials = [mat]
            let n = SCNNode(geometry: g)
            n.position = p
            n.castsShadow = true
            root.addChildNode(n)
            return n
        }
        switch type {
        case "p":
            _ = add(lathe(pawnProfile), SCNVector3Zero)
        case "r":
            _ = add(lathe(rookProfile), SCNVector3Zero)
            for i in 0..<4 {
                let a = Float(i) * .pi / 2 + .pi / 4
                let b = add(SCNBox(width: 0.14, height: 0.11, length: 0.1, chamferRadius: 0.015),
                            SCNVector3(0.215 * cos(a), 0.855, 0.215 * sin(a)))
                b.eulerAngles.y = -a + .pi / 2
            }
        case "n":
            _ = add(lathe(knightBase), SCNVector3Zero)
            let head = SCNShape(path: knightPath(), extrusionDepth: 0.3)
            head.chamferRadius = 0.03
            head.chamferMode = .both
            _ = add(head, SCNVector3(0, 0.17, 0))
            let eye = SCNSphere(radius: 0.028)
            let eyeMat = SCNMaterial()
            eyeMat.lightingModel = .physicallyBased
            eyeMat.diffuse.contents = UIColor(white: 0.08, alpha: 1)
            eye.materials = [eyeMat]
            for z: Float in [-0.15, 0.15] {
                let e = SCNNode(geometry: eye)
                e.position = SCNVector3(-0.12, 0.17 + 0.6, z)
                root.addChildNode(e)
            }
        case "b":
            _ = add(lathe(bishopProfile), SCNVector3Zero)
            _ = add(SCNSphere(radius: 0.05), SCNVector3(0, 1.02, 0))
        case "q":
            _ = add(lathe(queenProfile), SCNVector3Zero)
            for i in 0..<8 {
                let a = Float(i) * .pi / 4
                _ = add(SCNSphere(radius: 0.042), SCNVector3(0.235 * cos(a), 1.02, 0.235 * sin(a)))
            }
            _ = add(SCNSphere(radius: 0.07), SCNVector3(0, 1.11, 0))
        default: // king
            _ = add(lathe(kingProfile), SCNVector3Zero)
            _ = add(SCNBox(width: 0.075, height: 0.28, length: 0.075, chamferRadius: 0.012), SCNVector3(0, 1.2, 0))
            _ = add(SCNBox(width: 0.21, height: 0.075, length: 0.075, chamferRadius: 0.012), SCNVector3(0, 1.24, 0))
        }
        return root
    }

    // Profiles: (radius, height) from the bottom centre up to the top centre.
    private static let foot: [CGPoint] = [
        .init(x: 0, y: 0), .init(x: 0.37, y: 0), .init(x: 0.37, y: 0.05), .init(x: 0.345, y: 0.08),
        .init(x: 0.345, y: 0.1), .init(x: 0.3, y: 0.13),
    ]

    private static var pawnProfile: [CGPoint] {
        [.init(x: 0, y: 0), .init(x: 0.32, y: 0), .init(x: 0.32, y: 0.05), .init(x: 0.295, y: 0.08),
         .init(x: 0.295, y: 0.1), .init(x: 0.25, y: 0.13), .init(x: 0.18, y: 0.17), .init(x: 0.13, y: 0.24),
         .init(x: 0.105, y: 0.34), .init(x: 0.1, y: 0.4), .init(x: 0.175, y: 0.42), .init(x: 0.175, y: 0.445),
         .init(x: 0.11, y: 0.465)]
            + arc(cy: 0.585, r: 0.155, from: -50, to: 90, steps: 12)
    }

    private static var rookProfile: [CGPoint] {
        foot + [.init(x: 0.26, y: 0.17), .init(x: 0.225, y: 0.24), .init(x: 0.205, y: 0.5),
                .init(x: 0.225, y: 0.56), .init(x: 0.28, y: 0.58), .init(x: 0.28, y: 0.62),
                .init(x: 0.25, y: 0.64), .init(x: 0.25, y: 0.72), .init(x: 0.285, y: 0.75),
                .init(x: 0.285, y: 0.8), .init(x: 0.2, y: 0.8), .init(x: 0.2, y: 0.76), .init(x: 0, y: 0.76)]
    }

    private static var knightBase: [CGPoint] {
        foot + [.init(x: 0.27, y: 0.17), .init(x: 0.27, y: 0.19), .init(x: 0, y: 0.19)]
    }

    private static var bishopProfile: [CGPoint] {
        foot + [.init(x: 0.23, y: 0.18), .init(x: 0.165, y: 0.26), .init(x: 0.13, y: 0.4),
                .init(x: 0.12, y: 0.52), .init(x: 0.215, y: 0.55), .init(x: 0.215, y: 0.58),
                .init(x: 0.13, y: 0.6), .init(x: 0.155, y: 0.64), .init(x: 0.19, y: 0.7),
                .init(x: 0.195, y: 0.76), .init(x: 0.175, y: 0.83), .init(x: 0.135, y: 0.9),
                .init(x: 0.08, y: 0.95), .init(x: 0.03, y: 0.98), .init(x: 0, y: 0.985)]
    }

    private static var queenProfile: [CGPoint] {
        [.init(x: 0, y: 0), .init(x: 0.385, y: 0), .init(x: 0.385, y: 0.05), .init(x: 0.36, y: 0.08),
         .init(x: 0.36, y: 0.1), .init(x: 0.31, y: 0.13), .init(x: 0.245, y: 0.19), .init(x: 0.17, y: 0.3),
         .init(x: 0.13, y: 0.5), .init(x: 0.12, y: 0.68), .init(x: 0.225, y: 0.72), .init(x: 0.225, y: 0.75),
         .init(x: 0.14, y: 0.77), .init(x: 0.16, y: 0.82), .init(x: 0.21, y: 0.92), .init(x: 0.25, y: 1.0),
         .init(x: 0.2, y: 1.0), .init(x: 0.12, y: 1.03), .init(x: 0, y: 1.05)]
    }

    private static var kingProfile: [CGPoint] {
        [.init(x: 0, y: 0), .init(x: 0.385, y: 0), .init(x: 0.385, y: 0.05), .init(x: 0.36, y: 0.08),
         .init(x: 0.36, y: 0.1), .init(x: 0.31, y: 0.13), .init(x: 0.245, y: 0.19), .init(x: 0.17, y: 0.3),
         .init(x: 0.13, y: 0.52), .init(x: 0.12, y: 0.72), .init(x: 0.225, y: 0.76), .init(x: 0.225, y: 0.79),
         .init(x: 0.14, y: 0.81), .init(x: 0.17, y: 0.88), .init(x: 0.22, y: 0.97), .init(x: 0.22, y: 1.01),
         .init(x: 0.12, y: 1.06), .init(x: 0, y: 1.08)]
    }

    private static func arc(cy: CGFloat, r: CGFloat, from: CGFloat, to: CGFloat, steps: Int) -> [CGPoint] {
        (0...steps).map { i in
            let t = (from + (to - from) * CGFloat(i) / CGFloat(steps)) * .pi / 180
            return CGPoint(x: max(0, r * cos(t)), y: cy + r * sin(t))
        }
    }

    /// Side view of the knight's head, facing -x.
    private static func knightPath() -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0.25, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0.21, y: 0.5), controlPoint: CGPoint(x: 0.33, y: 0.24))
        p.addQuadCurve(to: CGPoint(x: 0.03, y: 0.74), controlPoint: CGPoint(x: 0.17, y: 0.7))
        p.addLine(to: CGPoint(x: -0.01, y: 0.85))
        p.addLine(to: CGPoint(x: -0.08, y: 0.73))
        p.addQuadCurve(to: CGPoint(x: -0.31, y: 0.5), controlPoint: CGPoint(x: -0.21, y: 0.7))
        p.addQuadCurve(to: CGPoint(x: -0.33, y: 0.39), controlPoint: CGPoint(x: -0.37, y: 0.45))
        p.addQuadCurve(to: CGPoint(x: -0.22, y: 0.34), controlPoint: CGPoint(x: -0.29, y: 0.33))
        p.addQuadCurve(to: CGPoint(x: -0.07, y: 0.37), controlPoint: CGPoint(x: -0.15, y: 0.3))
        p.addQuadCurve(to: CGPoint(x: -0.21, y: 0), controlPoint: CGPoint(x: -0.05, y: 0.16))
        p.close()
        p.flatness = 0.005
        return p
    }

    /// Revolve a (radius, height) profile around the vertical axis.
    static func lathe(_ profile: [CGPoint], segments: Int = 48) -> SCNGeometry {
        var verts: [SCNVector3] = []
        var norms: [SCNVector3] = []
        var idx: [UInt32] = []
        let count = profile.count
        guard count >= 2 else { return SCNGeometry() }

        // Normal of each profile edge, in the (r, y) plane, pointing outward.
        var edgeN: [CGPoint] = []
        for i in 0..<(count - 1) {
            let a = profile[i], b = profile[i + 1]
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max(1e-6, sqrt(dx * dx + dy * dy))
            edgeN.append(CGPoint(x: dy / len, y: -dx / len))
        }
        func blend(_ e: Int, _ other: Int?) -> CGPoint {
            guard let o = other, o >= 0, o < edgeN.count else { return edgeN[e] }
            let a = edgeN[e], b = edgeN[o]
            let dot = a.x * b.x + a.y * b.y
            if dot < 0.75 { return a } // sharp corner: keep the edge's own normal
            let x = a.x + b.x, y = a.y + b.y
            let l = max(1e-6, sqrt(x * x + y * y))
            return CGPoint(x: x / l, y: y / l)
        }

        for e in 0..<(count - 1) {
            let pts = [profile[e], profile[e + 1]]
            let ns = [blend(e, e - 1), blend(e, e + 1)]
            let base = UInt32(verts.count)
            for k in 0..<2 {
                for s in 0...segments {
                    let th = Float(s) / Float(segments) * 2 * .pi
                    let c = cos(th), sn = sin(th)
                    let r = Float(pts[k].x), y = Float(pts[k].y)
                    verts.append(SCNVector3(r * c, y, r * sn))
                    norms.append(SCNVector3(Float(ns[k].x) * c, Float(ns[k].y), Float(ns[k].x) * sn))
                }
            }
            let row = UInt32(segments + 1)
            for s in 0..<UInt32(segments) {
                let a0 = base + s, a1 = base + s + 1
                let b0 = base + row + s, b1 = base + row + s + 1
                idx += [a0, b0, a1, a1, b0, b1]
            }
        }
        let vs = SCNGeometrySource(vertices: verts)
        let ns = SCNGeometrySource(normals: norms)
        let el = SCNGeometryElement(indices: idx, primitiveType: .triangles)
        return SCNGeometry(sources: [vs, ns], elements: [el])
    }
}
