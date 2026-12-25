import CoreGraphics
import Foundation

/// The clothes Pasha wears around his neck and on his back, seen from the side. One picture
/// can't follow him there: his neck stretches and his back arches with every stride. So these
/// are drawn along his own lines in each frame (pet-cuts.json, traced from his art), in the
/// style of the pictures: a dark line round them, light from above.
struct PetTailor {
    enum Piece: Equatable {
        case coat, scarf, bandana
        /// `tied`: its band and clasp are in sight.
        case cape(tied: Bool)
    }

    /// His lines in a frame, as if he faced right: cell units, y down.
    struct Cut: Decodable, Equatable {
        /// Where his collar ends, under his chin.
        let throat: [CGFloat]
        /// How far his collar slopes, in degrees clockwise.
        let collar: CGFloat
        /// As wide as his neck looks: less when he's half turned.
        let span: CGFloat
        /// Two points on his back: where a coat ends, and between there and his neck.
        let back: [CGFloat]
        /// On his chest, a little under his throat.
        let chest: [CGFloat]
        /// How far behind his eye his ear begins.
        let ear: CGFloat
        /// Round his head and ears, x and y in turn.
        let chin: [CGFloat]
    }

    let cut: Cut
    /// 0 to 1 through the animation.
    let phase: CGFloat
    /// How much what hangs loose flies behind him, 0 to 1.
    let wind: CGFloat
    private let throat: CGPoint
    private let chest: CGPoint
    /// Along his collar to his throat, and square to it onto his body.
    private let forward: CGPoint
    private let down: CGPoint
    /// Lengths along his collar are for a neck seen square from the side.
    private let width: CGFloat

    /// nil when a line is missing.
    init?(cut: Cut, phase: CGFloat, wind: CGFloat) {
        guard cut.throat.count == 2, cut.back.count == 4, cut.chest.count == 2, cut.chin.count > 5 else { return nil }
        self.cut = cut
        self.phase = phase
        self.wind = wind
        throat = CGPoint(x: cut.throat[0], y: cut.throat[1])
        chest = CGPoint(x: cut.chest[0], y: cut.chest[1])
        let angle = cut.collar * .pi / 180
        forward = CGPoint(x: cos(angle), y: sin(angle))
        down = CGPoint(x: -sin(angle), y: cos(angle))
        width = cut.span / Self.neck
    }

    /// Draws `piece` in a context whose y goes down, 256 units a cell. His head belongs over it.
    func draw(_ piece: Piece, in context: CGContext) {
        context.setLineJoin(.round)
        context.setLineCap(.round)
        switch piece {
        case .coat: coat(in: context)
        case .scarf: scarf(in: context)
        case .bandana: bandana(in: context)
        case .cape(let tied): cape(tied: tied, in: context)
        }
    }

    /// Round his head and ears.
    var head: CGPath {
        let path = CGMutablePath()
        path.addLines(between: stride(from: 0, to: cut.chin.count - 1, by: 2).map { CGPoint(x: cut.chin[$0], y: cut.chin[$0 + 1]) })
        path.closeSubpath()
        return path
    }

    // MARK: - Points on him

    private static let neck: CGFloat = 38
    /// How far a collar hangs in its middle.
    private static let sag: CGFloat = 4.5
    /// Nothing hangs lower than his paws stand.
    static let floor: CGFloat = 238
    /// How far under his ear what goes round his neck still goes.
    static let hidden: CGFloat = 49

    /// By his collar: `back` from his throat along it, and `under` it.
    func collar(_ back: CGFloat, _ under: CGFloat) -> CGPoint {
        let half = Self.neck / 2
        let sag = Self.sag * max(-0.6, 1 - pow((back - half) / half, 2))
        return offset(throat, -back * width, under + sag)
    }

    func collarLine(from start: CGFloat, to end: CGFloat, under: CGFloat) -> [CGPoint] {
        (0...8).map { collar(start + (end - start) * CGFloat($0) / 8, under) }
    }

    private func offset(_ point: CGPoint, _ along: CGFloat, _ under: CGFloat) -> CGPoint {
        CGPoint(x: point.x + forward.x * along + down.x * under, y: point.y + forward.y * along + down.y * under)
    }

    private func offTheFloor(_ point: CGPoint, by room: CGFloat = 0) -> CGPoint {
        CGPoint(x: point.x, y: min(point.y, Self.floor - room))
    }

    /// Goes to and fro once a cycle, so a cycle ends as it began.
    private var sway: CGFloat { sin(phase * 2 * .pi) }

    // MARK: - Raincoat

    private func coat(in context: CGContext) {
        let yellow = Self.yellow, shade = Self.color(0xE59A00), light = Self.color(0xFFE583)
        let end = CGPoint(x: cut.back[0], y: cut.back[1]), middle = CGPoint(x: cut.back[2], y: cut.back[3])
        // Along his back to his neck, and square to it.
        let nape = collar(46, -4), length = max(1, hypot(nape.x - end.x, nape.y - end.y))
        let ahead = CGPoint(x: (nape.x - end.x) / length, y: (nape.y - end.y) / length)
        func onBack(_ point: CGPoint, _ along: CGFloat, _ under: CGFloat) -> CGPoint {
            CGPoint(x: point.x + ahead.x * along - ahead.y * under, y: point.y + ahead.y * along + ahead.x * under)
        }
        let flap = sway * 2.2 * (0.4 + wind)
        let rear = offTheFloor(onBack(end, -5 - flap, 38 + flap), by: 8)
        let front = offset(chest, 3.5, 0), hem = offTheFloor(offset(chest, -1.5, 6), by: 8)
        let belly = CGPoint(x: (rear.x + hem.x) / 2, y: (rear.y + hem.y) / 2 + 5)
        let throat = collar(-2.5, 0)

        func hemLine(on path: CGMutablePath) {
            path.addQuadCurve(to: belly, control: CGPoint(x: rear.x + (belly.x - rear.x) * 0.4, y: rear.y + (belly.y - 5 - rear.y) * 0.4 + 7))
            path.addQuadCurve(to: hem, control: CGPoint(x: belly.x + (hem.x - belly.x) * 0.6, y: belly.y - 5 + (hem.y - belly.y + 5) * 0.6 + 6))
        }
        let shape = CGMutablePath()
        shape.move(to: nape)
        shape.addQuadCurve(to: onBack(middle, 0, -5), control: onBack(middle, 12, -5))
        shape.addQuadCurve(to: onBack(end, -1, -4.5), control: onBack(middle, -10, -5))
        shape.addQuadCurve(to: rear, control: onBack(end, -7, 16))
        hemLine(on: shape)
        shape.addQuadCurve(to: front, control: offset(front, 0, 5))
        shape.addQuadCurve(to: throat, control: offset(CGPoint(x: (front.x + throat.x) / 2, y: (front.y + throat.y) / 2), 2, 0))
        shape.addLine(to: collar(46, 0))
        shape.closeSubpath()
        Self.fill(shape, yellow, line: 5, in: context) {
            // Darker further down.
            if let gradient = CGGradient(colorsSpace: nil, colors: [shade.copy(alpha: 0) ?? shade, shade] as CFArray, locations: [0.3, 1]) {
                context.drawLinearGradient(gradient, start: middle, end: onBack(middle, 0, 58), options: .drawsAfterEndLocation)
            }
            // The shine along his back, a fold, and the seam of the hem.
            context.move(to: onBack(end, 6, 4))
            context.addQuadCurve(to: onBack(middle, 6, 4), control: onBack(middle, -8, 3))
            Self.stroke(light, 4, in: context)
            context.move(to: onBack(middle, 4, 14))
            context.addQuadCurve(to: onBack(middle, -4, 30), control: onBack(middle, 3, 22))
            Self.stroke(shade, 1.8, in: context)
            let seam = CGMutablePath()
            seam.move(to: rear)
            hemLine(on: seam)
            context.translateBy(x: ahead.y * 5.5, y: -ahead.x * 5.5)
            context.addPath(seam)
            Self.stroke(shade, 1.5, in: context)
        }

        // Where it closes.
        let top = collar(6, 8), bottom = offset(hem, -7, -1)
        context.move(to: top)
        context.addQuadCurve(to: bottom, control: offset(CGPoint(x: (top.x + bottom.x) / 2, y: (top.y + bottom.y) / 2), 2.5, 0))
        Self.stroke(Self.color(0x7A4A00, 0.8), 1.5, in: context)
        // Its collar, turned down.
        let turned = Self.curve(collarLine(from: Self.hidden, to: -3, under: -6))
        turned.addLines(to: [collar(-2, 5), collar(5, 11)] + collarLine(from: 12, to: Self.hidden, under: 7.5))
        turned.closeSubpath()
        Self.fill(turned, Self.color(0xFFCB33), line: 4.2, in: context) {
            context.addPath(Self.curve(collarLine(from: Self.hidden, to: 0, under: -2.5)))
            Self.stroke(light, 2.6, in: context)
            context.addPath(Self.curve(collarLine(from: Self.hidden, to: 6, under: 6.5)))
            Self.stroke(shade.copy(alpha: 0.7) ?? shade, 2.4, in: context)
        }
        // No room for buttons with his chest on the floor.
        guard bottom.y - top.y > 14 else { return }
        for part in [CGFloat(0.45), 0.85] {
            let button = offset(CGPoint(x: top.x + (bottom.x - top.x) * part, y: top.y + (bottom.y - top.y) * part), 4.6, 0)
            for (radius, color) in [(CGFloat(2.7), Self.line), (1.6, Self.color(0xF4E3B8))] {
                context.setFillColor(color)
                context.fillEllipse(in: CGRect(x: button.x - radius, y: button.y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }

    // MARK: - Scarf

    private func scarf(in context: CGContext) {
        // The loose end first: it comes out from under the rest.
        let step: CGFloat = 6.2, resting = Self.floor - 6
        let angle = (96 + wind * 62 + sway * (4 + wind * 5)) * .pi / 180
        let bend = (sway * 0.25 + 0.15) * (0.4 + wind) * 0.9
        var tail = [collar(13, 7)]
        for index in 1...6 {
            let last = tail[index - 1]
            let heading = angle + bend * sin(CGFloat(index) / 6 * .pi * 1.3 + phase * 2 * .pi)
            let next = CGPoint(x: last.x + cos(heading) * step * max(0.7, width), y: last.y + sin(heading) * step)
            // On the ground it lies behind him.
            tail.append(next.y > resting ? CGPoint(x: last.x - 6, y: resting) : next)
        }
        looseEnd(along: tail, in: context)
        // Twice around.
        wrap(under: 9.5, to: 1.5, in: context)
        wrap(under: -1.5, to: -1.5, in: context)
    }

    private static let wool = color(0xE3242B)
    private static let rib = color(0xA3121B, 0.55)
    private static let woolLight = color(0xFF6A62, 0.55)

    private func wrap(under: CGFloat, to end: CGFloat, in context: CGContext) {
        let thickness: CGFloat = 12.5
        let middle = Self.curve(collarLine(from: Self.hidden, to: end, under: under))
        let shape = middle.copy(strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 1)
        // The outline of a stroke crosses itself: the line is a wider stroke under it.
        context.addPath(middle)
        Self.stroke(Self.line, thickness + 4.4, in: context)
        context.addPath(middle)
        Self.stroke(Self.wool, thickness, in: context)
        context.saveGState()
        context.addPath(shape)
        context.clip()
        for back in stride(from: end - 2, through: Self.hidden, by: 5) {
            context.move(to: collar(back + 1.2, under - thickness / 2))
            context.addQuadCurve(to: collar(back + 1.2, under + thickness / 2), control: collar(back - 1.4, under))
        }
        Self.stroke(Self.rib, 1.3, in: context)
        context.addPath(Self.curve(collarLine(from: Self.hidden, to: end, under: under - thickness * 0.27)))
        Self.stroke(Self.woolLight, 2.2, in: context)
        context.addPath(Self.curve(collarLine(from: Self.hidden, to: end, under: under + thickness * 0.42)))
        Self.stroke(Self.rib, 2.6, in: context)
        context.restoreGState()
    }

    private func looseEnd(along spine: [CGPoint], in context: CGContext) {
        let half: CGFloat = 7, last = spine.count - 1
        /// `aside` of the middle at one of its points.
        func edge(_ index: Int, _ aside: CGFloat) -> CGPoint {
            let from = spine[max(0, index - 1)], to = spine[min(last, index + 1)]
            let length = max(0.01, hypot(to.x - from.x, to.y - from.y))
            return CGPoint(x: spine[index].x - (to.y - from.y) / length * aside, y: spine[index].y + (to.x - from.x) / length * aside)
        }
        let before = spine[last - 1], length = max(0.01, hypot(spine[last].x - before.x, spine[last].y - before.y))
        let fringe = CGPoint(x: (spine[last].x - before.x) / length * 5.5, y: (spine[last].y - before.y) / length * 5.5)
        for (color, thickness) in [(Self.line, CGFloat(5.6)), (Self.wool, 2.4)] {
            for aside in [-half + 1.2, -half / 3, half / 3, half - 1.2] {
                let start = edge(last, aside)
                context.move(to: start)
                context.addLine(to: CGPoint(x: start.x + fringe.x, y: start.y + fringe.y))
            }
            Self.stroke(color, thickness, in: context)
        }
        let shape = Self.curve(spine.indices.map { edge($0, -half) })
        shape.addLines(to: spine.indices.reversed().map { edge($0, half) })
        shape.closeSubpath()
        Self.fill(shape, Self.wool, line: 4.4, in: context) {
            for aside in [-half / 2, 0, half / 2] { context.addPath(Self.curve(spine.indices.map { edge($0, aside) })) }
            Self.stroke(Self.rib, 1.2, in: context)
            context.addPath(Self.curve(spine.indices.map { edge($0, half * 0.8) }))
            Self.stroke(Self.woolLight, 2, in: context)
        }
    }

    // MARK: - Bandana

    private func bandana(in context: CGContext) {
        let fold = Self.color(0xA5121A, 0.6)
        // Down his chest, its tip loose.
        let tip = offTheFloor(offset(chest, -9 - wind * 5, 13 + sway * (1 + wind * 1.5)))
        let shape = Self.curve(collarLine(from: Self.hidden + 7, to: -2, under: -5))
        shape.addQuadCurve(to: tip, control: offset(chest, 2.5, 0))
        shape.addQuadCurve(to: collar(Self.hidden + 7, 3), control: collar(40, 14))
        shape.closeSubpath()
        Self.fill(shape, Self.color(0xE8232A), line: 4.4, in: context) {
            for (back, part) in [(CGFloat(34), CGFloat(0.45)), (24, 0.62), (13, 0.75)] {
                let start = collar(back, 3)
                let end = CGPoint(x: start.x + (tip.x - start.x) * part, y: start.y + (tip.y - start.y) * part)
                context.move(to: start)
                context.addQuadCurve(to: end, control: offset(CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), -3, 1))
            }
            Self.stroke(fold, 1.8, in: context)
            context.addPath(Self.curve(collarLine(from: Self.hidden + 7, to: -2, under: 1)))
            Self.stroke(fold, 1.4, in: context)
            context.addPath(Self.curve(collarLine(from: Self.hidden + 7, to: 0, under: -2.4)))
            Self.stroke(Self.color(0xFF7A70, 0.7), 1.8, in: context)
        }
    }

    // MARK: - Drawing

    /// The line round everything in his art.
    static let line = color(0x2A0F05)
    /// The raincoat's.
    static let yellow = color(0xFFC21A)

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    /// Strokes the context's path.
    static func stroke(_ color: CGColor, _ width: CGFloat, in context: CGContext) {
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.strokePath()
    }

    /// A shape with a line round it, and what's drawn on it kept inside.
    static func fill(_ shape: CGPath, _ color: CGColor, line: CGFloat, in context: CGContext, details: () -> Void) {
        context.addPath(shape)
        stroke(Self.line, line, in: context)
        context.addPath(shape)
        context.setFillColor(color)
        context.fillPath()
        context.saveGState()
        context.addPath(shape)
        context.clip()
        details()
        context.restoreGState()
    }

    /// A smooth line through all of `points` (Catmull-Rom).
    static func curve(_ points: [CGPoint]) -> CGMutablePath {
        let path = CGMutablePath(), last = points.count - 1
        path.move(to: points[0])
        for index in 0..<last {
            let before = points[max(0, index - 1)], from = points[index], to = points[index + 1], after = points[min(last, index + 2)]
            path.addCurve(to: to, control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
                          control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6))
        }
        return path
    }
}

extension CGMutablePath {
    /// On from where it is, straight from point to point.
    func addLines(to points: [CGPoint]) {
        for point in points { addLine(to: point) }
    }
}
