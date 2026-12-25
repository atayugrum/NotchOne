import CoreGraphics
import Foundation

/// The superhero's cape, for all the stars of Pasha's run. It's drawn from every side: from the
/// front it hangs behind him, tied under his chin; from behind it covers his back; from the side
/// it streams from his neck.
enum PetCape {
    fileprivate static let red = PetTailor.color(0xE02430)
    fileprivate static let dark = PetTailor.color(0x9E0F1E)
    fileprivate static let light = PetTailor.color(0xFF6B62, 0.75)
    fileprivate static let gold = PetTailor.color(0xFFC83A)

    /// On him facing us, `neck` the middle of his collar; y goes down, 256 units a cell. He's
    /// already drawn: the cape goes behind him.
    static func front(neck: CGPoint, degrees: CGFloat, phase: CGFloat, in context: CGContext) {
        context.saveGState()
        context.setBlendMode(.destinationOver)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setBlendMode(.normal)
        hanging(from: neck, top: 36, bottom: 82, length: 76, degrees: degrees * 0.5, phase: phase, star: false, in: context)
        context.endTransparencyLayer()
        context.restoreGState()

        // Tied under his chin.
        context.saveGState()
        context.translateBy(x: neck.x, y: neck.y)
        context.rotate(by: degrees * .pi / 180)
        for side in [CGFloat(-1), 1] {
            let strap = CGMutablePath()
            strap.move(to: CGPoint(x: side * 29, y: -9))
            strap.addQuadCurve(to: CGPoint(x: side * 3, y: 5), control: CGPoint(x: side * 18, y: 3))
            context.addPath(strap)
            PetTailor.stroke(PetTailor.line, 11.5, in: context)
            context.addPath(strap)
            PetTailor.stroke(red, 7.5, in: context)
        }
        clasp(at: CGPoint(x: 0, y: 5), in: context)
        context.restoreGState()
    }

    /// On his back, seen from behind.
    static func back(neck: CGPoint, phase: CGFloat, in context: CGContext) {
        hanging(from: CGPoint(x: neck.x, y: neck.y + 4), top: 24, bottom: 46, length: 70, degrees: 0, phase: phase, star: true, in: context)
    }

    private static func hanging(from neck: CGPoint, top: CGFloat, bottom: CGFloat, length: CGFloat, degrees: CGFloat,
                                phase: CGFloat, star: Bool, in context: CGContext) {
        let sway = sin(phase * 2 * .pi) * 3, end = min(neck.y + length, PetTailor.floor - 3)
        let lean = tan(degrees * .pi / 180) * length
        func at(_ across: CGFloat, _ down: CGFloat) -> CGPoint {
            let half = top + (bottom - top) * pow(down, 0.6)
            return CGPoint(x: neck.x + across * half + (sway - lean) * down, y: neck.y - 8 + (end - neck.y + 8) * down)
        }
        let hem = [1, 0.5, 0, -0.5, -1].map { across in
            CGPoint(x: at(across, 1).x, y: at(across, 1).y - (abs(across) == 0.5 ? 5 : 0))
        }
        let shape = CGMutablePath()
        shape.move(to: at(-1, 0))
        shape.addQuadCurve(to: at(1, 0), control: CGPoint(x: neck.x, y: neck.y - 2))
        shape.addQuadCurve(to: hem[0], control: at(1, 0.45))
        for (from, to) in zip(hem, hem.dropFirst()) {
            shape.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: max(from.y, to.y) + 1))
        }
        shape.addQuadCurve(to: at(-1, 0), control: at(-1, 0.45))
        shape.closeSubpath()
        context.setLineJoin(.round)
        context.setLineCap(.round)
        PetTailor.fill(shape, red, line: 5, in: context) {
            for across in [CGFloat(-0.62), -0.22, 0.22, 0.62] {
                context.move(to: at(across * 0.7, 0.2))
                context.addQuadCurve(to: at(across, 1.05), control: at(across * 0.9, 0.6))
            }
            PetTailor.stroke(dark, 2.2, in: context)
            context.move(to: at(-0.82, 0.12))
            context.addQuadCurve(to: at(-0.86, 0.85), control: at(-0.84, 0.5))
            PetTailor.stroke(light, 3, in: context)
        }
        if star { self.star(at: at(0, 0.5), radius: 12, in: context) }
    }

    fileprivate static func clasp(at point: CGPoint, in context: CGContext) {
        for (radius, color) in [(CGFloat(7), PetTailor.line), (5, gold)] {
            context.setFillColor(color)
            context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }
        context.setFillColor(PetTailor.color(0xFFF0B0))
        context.fillEllipse(in: CGRect(x: point.x - 2.6, y: point.y - 3, width: 2.8, height: 2.8))
    }

    fileprivate static func star(at middle: CGPoint, radius: CGFloat, turned degrees: CGFloat = 0, in context: CGContext) {
        let shape = CGMutablePath()
        shape.addLines(between: (0..<10).map { index in
            let angle = (CGFloat(index) * 36 - 90 + degrees) * .pi / 180, length = index.isMultiple(of: 2) ? radius : radius * 0.48
            return CGPoint(x: middle.x + cos(angle) * length, y: middle.y + sin(angle) * length)
        })
        shape.closeSubpath()
        PetTailor.fill(shape, gold, line: 3.4, in: context) {}
    }
}

extension PetTailor {
    /// From his neck along his back, flying higher the faster he goes.
    func cape(tied: Bool, in context: CGContext) {
        let end = CGPoint(x: cut.back[0], y: cut.back[1]), nape = collar(40, 0)
        /// Which way is back, along him; clockwise lifts it off him.
        let along = atan2(end.y - nape.y, end.x - nape.x)
        let steps = 7, step = 13 + 2.5 * wind
        var spine = [collar(34, 6)]
        for index in 1...steps {
            let part = CGFloat(index) / CGFloat(steps)
            // A wave runs down it; still air lets it hang.
            let wave = sin((phase - part * 0.9) * 2 * .pi) * (0.06 + 0.42 * wind) * part
            let heading = along + (wind - 0.45) * 1.1 * part + wave
            let last = spine[index - 1]
            spine.append(CGPoint(x: last.x + cos(heading) * step, y: last.y + sin(heading) * step))
        }
        /// `side` -1 is its upper edge, 1 the lower.
        func edge(_ index: Int, _ side: CGFloat) -> CGPoint {
            let from = spine[max(0, index - 1)], to = spine[min(steps, index + 1)], reach = max(0.01, hypot(to.x - from.x, to.y - from.y))
            let part = CGFloat(index) / CGFloat(steps), half = 9 + 16 * pow(part, 0.8)
            let point = CGPoint(x: spine[index].x + (to.y - from.y) / reach * half * side, y: spine[index].y - (to.x - from.x) / reach * half * side)
            return CGPoint(x: point.x, y: min(point.y, Self.floor - 4))
        }
        let upper = (0...steps).map { edge($0, -1) }, lower = (0...steps).map { edge($0, 1) }
        let shape = Self.curve(upper)
        let hem = CGPoint(x: (upper[steps].x + lower[steps].x) / 2, y: (upper[steps].y + lower[steps].y) / 2)
        let inward = CGPoint(x: spine[steps - 1].x - spine[steps].x, y: spine[steps - 1].y - spine[steps].y)
        for (from, to) in [(upper[steps], hem), (hem, lower[steps])] {
            shape.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2 - inward.x * 0.35, y: (from.y + to.y) / 2 - inward.y * 0.35))
        }
        shape.addLines(to: lower.dropLast().reversed())
        shape.closeSubpath()
        Self.fill(shape, PetCape.red, line: 5, in: context) {
            for side in [CGFloat(-0.35), 0.35] {
                context.addPath(Self.curve((1...steps).map { edge($0, side) }))
                Self.stroke(PetCape.dark, 2, in: context)
            }
            context.addPath(Self.curve((1...steps).map { edge($0, -0.74) }))
            Self.stroke(PetCape.light, 3, in: context)
        }
        PetCape.star(at: spine[5], radius: 10, turned: (along + .pi) * 180 / .pi * 0.6, in: context)

        // Round his neck to the clasp under his chin.
        guard tied else { return }
        let band = Self.curve(collarLine(from: Self.hidden, to: 3, under: 1))
        context.addPath(band)
        Self.stroke(Self.line, 12, in: context)
        context.addPath(band)
        Self.stroke(PetCape.red, 7.8, in: context)
        PetCape.clasp(at: collar(4, 2), in: context)
    }
}
