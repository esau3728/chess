import SwiftUI

/// Flat board. Tap a piece then a square, or drag the piece.
struct Board2DView: View {
    let input: BoardInput
    let onTap: (String) -> Void
    let onDrop: (String, String) -> Void
    let canDrag: (String) -> Bool

    @State private var tracker = PieceTracker()
    @State private var dragFrom: String?
    @State private var dragPoint: CGPoint = .zero

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let sq = side / 8
            ZStack(alignment: .topLeading) {
                squares(sq: sq)
                ForEach(tracker.pieces) { p in
                    let dragging = dragFrom == p.square
                    let hidden = input.pendingTo == p.square && input.pendingFrom != nil
                    PieceView(piece: p.piece, size: sq)
                        .shadow(color: .black.opacity(dragging ? 0.3 : 0.12), radius: dragging ? 6 : 1.5, y: dragging ? 6 : 1)
                        .frame(width: sq, height: sq)
                        .scaleEffect(dragging ? 1.25 : 1)
                        .position(dragging ? dragPoint : center(displaySquare(p.square), sq))
                        .opacity(hidden ? 0 : 1)
                        .zIndex(dragging ? 10 : 1)
                        .transition(.opacity)
                }
            }
            .frame(width: side, height: side)
            .clipped()
            .contentShape(Rectangle())
            .gesture(drag(sq: sq))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { tracker.update(BoardPosition(fen: input.fen), lastFrom: input.lastFrom, lastTo: input.lastTo) }
        .onChange(of: input.fen) {
            withAnimation(.easeOut(duration: 0.2)) {
                tracker.update(BoardPosition(fen: input.fen), lastFrom: input.lastFrom, lastTo: input.lastTo)
            }
        }
        .animation(.easeOut(duration: 0.18), value: input.pendingTo)
    }

    private func displaySquare(_ s: String) -> String {
        if let f = input.pendingFrom, let t = input.pendingTo, s == f { return t }
        return s
    }

    // MARK: Geometry

    private func cell(_ s: String) -> (col: Int, row: Int)? {
        guard let c = Sq.coords(s) else { return nil }
        return input.flipped ? (7 - c.file, c.rank) : (c.file, 7 - c.rank)
    }

    private func center(_ s: String, _ sq: CGFloat) -> CGPoint {
        guard let c = cell(s) else { return .zero }
        return CGPoint(x: (CGFloat(c.col) + 0.5) * sq, y: (CGFloat(c.row) + 0.5) * sq)
    }

    private func square(at p: CGPoint, _ sq: CGFloat) -> String? {
        let col = Int(floor(p.x / sq))
        let row = Int(floor(p.y / sq))
        guard (0..<8).contains(col), (0..<8).contains(row) else { return nil }
        let file = input.flipped ? 7 - col : col
        let rank = input.flipped ? row : 7 - row
        return Sq.name(file: file, rank: rank)
    }

    // MARK: Drawing

    private func squares(sq: CGFloat) -> some View {
        let input = self.input
        return Canvas { ctx, _ in
            let pos = BoardPosition(fen: input.fen)
            for s in Sq.all {
                guard let c = cell(s), let co = Sq.coords(s) else { continue }
                let rect = CGRect(x: CGFloat(c.col) * sq, y: CGFloat(c.row) * sq, width: sq, height: sq)
                let light = (co.file + co.rank) % 2 == 1
                ctx.fill(Path(rect), with: .color(light ? input.theme.light : input.theme.dark))

                if s == input.lastFrom || s == input.lastTo {
                    ctx.fill(Path(rect), with: .color(Color(hex: 0xD9B44A, alpha: 0.45)))
                }
                if s == input.selected {
                    ctx.fill(Path(rect), with: .color(Color(hex: 0x8F5E3B, alpha: 0.55)))
                }
                if s == input.checkSquare {
                    let g = Gradient(colors: [Color(hex: 0xC0392B, alpha: 0.9), Color(hex: 0xC0392B, alpha: 0)])
                    ctx.fill(Path(rect), with: .radialGradient(g, center: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0, endRadius: sq * 0.62))
                }
                if input.showCoords {
                    let ink = light ? input.theme.dark : input.theme.light
                    if c.row == 7 {
                        ctx.draw(Text(String(Sq.files[co.file])).font(Theme.font(sq * 0.19, .semibold)).foregroundColor(ink),
                                 at: CGPoint(x: rect.maxX - sq * 0.1, y: rect.maxY - sq * 0.06), anchor: .bottomTrailing)
                    }
                    if c.col == 0 {
                        ctx.draw(Text("\(co.rank + 1)").font(Theme.font(sq * 0.19, .semibold)).foregroundColor(ink),
                                 at: CGPoint(x: rect.minX + sq * 0.08, y: rect.minY + sq * 0.05), anchor: .topLeading)
                    }
                }
            }
            for t in input.targets {
                guard let c = cell(t) else { continue }
                let mid = CGPoint(x: (CGFloat(c.col) + 0.5) * sq, y: (CGFloat(c.row) + 0.5) * sq)
                if pos.pieces[t] != nil {
                    let r = sq * 0.44
                    let ring = Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2))
                    ctx.stroke(ring, with: .color(.black.opacity(0.22)), lineWidth: sq * 0.07)
                } else {
                    let r = sq * 0.16
                    ctx.fill(Path(ellipseIn: CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2)), with: .color(.black.opacity(0.2)))
                }
            }
        }
    }

    // MARK: Gestures

    private func drag(sq: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if dragFrom == nil, hypot(v.translation.width, v.translation.height) > 6,
                   let start = square(at: v.startLocation, sq), canDrag(start) {
                    if input.selected != start { onTap(start) }
                    dragFrom = start
                }
                if dragFrom != nil { dragPoint = v.location }
            }
            .onEnded { v in
                if let from = dragFrom {
                    let to = square(at: v.location, sq)
                    withAnimation(.easeOut(duration: 0.15)) { dragFrom = nil }
                    if let to, to != from { onDrop(from, to) }
                } else if hypot(v.translation.width, v.translation.height) < 10, let s = square(at: v.location, sq) {
                    onTap(s)
                }
            }
    }
}
