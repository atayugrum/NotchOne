import AppKit
import SwiftUI

/// Pasha's clothes in every pose: each item drawn on its own (pet-accessories) and put on
/// his head, eyes or neck in every frame, from where those are in his art
/// (pet-anchors.json, made by following his head through each animation). A cell is 256 units.
/// From the side, what goes around his neck or his back is cut to him instead (`PetTailor`).
struct PetDress: @unchecked Sendable {
    /// Where an item goes.
    enum Spot { case head, eyes, neck }

    /// One piece of clothing: its column on the accessory sheet (head items on the first two
    /// rows, neck items on the last two; front then side), where it goes, and for a hat how
    /// far down over the head it comes (units of the item's picture).
    struct Item {
        let column: Int
        let spot: Spot
        let cover: CGFloat
        /// Only seen from the front or side; from behind (a spin) it hides.
        var hidesFromBehind = false
        let side: SideFit
    }

    /// From the side, a picture on a spot or a piece cut to his lines.
    enum SideFit {
        case picture(SidePicture)
        case cut(PetTailor.Piece)
    }

    /// How an item sits on him seen from the side, facing right. The side pictures lean back and
    /// are as big as the front ones, while his head and neck are narrower from there.
    struct SidePicture {
        let scale: CGFloat
        /// Clockwise, to bring the picture level with his head or collar.
        let degrees: CGFloat
        /// The point of the picture that goes on the spot, in parts of its size.
        let attach: CGPoint
        /// How far off the spot, in cell units, turning with his head.
        let offset: CGPoint
    }

    static let rainHat = Item(column: 0, spot: .head, cover: 60, side: .picture(SidePicture(
        scale: 0.78, degrees: 17, attach: CGPoint(x: 0.5, y: 0.66), offset: CGPoint(x: 7, y: 22))))
    static let beanie = Item(column: 1, spot: .head, cover: 44, side: .picture(SidePicture(
        scale: 0.86, degrees: 17, attach: CGPoint(x: 0.5, y: 0.7), offset: CGPoint(x: 6, y: 18))))
    static let partyHat = Item(column: 2, spot: .head, cover: 12, side: .picture(SidePicture(
        scale: 1.15, degrees: 14, attach: CGPoint(x: 0.46, y: 0.86), offset: CGPoint(x: 7, y: 16))))
    /// From the side, by the lens.
    static let sunglasses = Item(column: 3, spot: .eyes, cover: 0, hidesFromBehind: true, side: .picture(SidePicture(
        scale: 1.2, degrees: 0, attach: CGPoint(x: 0.85, y: 0.5), offset: CGPoint(x: 0, y: 2))))
    static let bandana = Item(column: 0, spot: .neck, cover: 4, hidesFromBehind: true, side: .cut(.bandana))
    static let bowTie = Item(column: 1, spot: .neck, cover: 0, hidesFromBehind: true, side: .picture(SidePicture(
        scale: 1, degrees: 10, attach: CGPoint(x: 0.5, y: 0.5), offset: CGPoint(x: 7, y: 3))))
    static let scarf = Item(column: 2, spot: .neck, cover: 10, side: .cut(.scarf))
    static let rainCape = Item(column: 3, spot: .neck, cover: 6, side: .cut(.coat))

    /// What's around his neck turns with his head only in part: from the side, and facing us.
    private static let neckTurn: CGFloat = 0.6
    private static let frontNeckTurn: CGFloat = 0.35

    /// What each outfit is made of, the neck first so a hat brim sits over a collar.
    static func items(for outfit: PetOutfit) -> [Item] {
        switch outfit {
        case .raincoat: [rainCape, rainHat]
        case .sunglasses: [sunglasses]
        case .winter: [scarf, beanie]
        case .partyHat: [partyHat]
        case .bandana: [bandana]
        case .bowTie: [bowTie]
        // No picture: `PetCape` draws it from every side.
        case .cape: []
        }
    }

    // MARK: - Where his head is

    struct Frame: Decodable, Equatable {
        var head: [CGFloat]?
        var eyes: [CGFloat]?
        var neck: [CGFloat]?
        /// Degrees the head is turned in this frame, clockwise.
        var turn: CGFloat?
        /// "front", "side" or "back" when it differs from the animation's.
        var view: String?
        /// A side view facing left within a right-facing animation (a spin).
        var flip: Bool?
    }

    struct Anchors: Decodable, Equatable {
        let view: String
        let turn: CGFloat
        let hats: Bool
        let glasses: Bool
        let neck: Bool
        let frames: [Frame]
    }

    /// Where an item lands in a frame: its picture's rectangle in cell units, the point it
    /// turns about (from the rectangle's top left) and by how much, and whether it's mirrored.
    struct Placement: Equatable {
        let rect: CGRect
        let pivot: CGPoint
        let degrees: CGFloat
        let mirrored: Bool
    }

    private let pictures: [[CGImage]]   // [row][column], cropped to the item
    private let anchors: [String: Anchors]
    /// His lines in every frame seen from the side (pet-cuts.json, traced from the art).
    private let cuts: [String: [PetTailor.Cut?]]
    /// The raincoat's picture shows its front.
    private let capeFromBehind: CGImage?

    @MainActor static let shared: PetDress? = {
        guard let sheetURL = Bundle.main.url(forResource: "pet-accessories", withExtension: "webp")
                ?? Bundle.main.url(forResource: "pet-accessories", withExtension: "png"),
              let sheet = NSImage(contentsOf: sheetURL)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let anchorsURL = Bundle.main.url(forResource: "pet-anchors", withExtension: "json"),
              let data = try? Data(contentsOf: anchorsURL),
              let anchors = try? JSONDecoder().decode([String: Anchors?].self, from: data)
        else { return nil }
        // Without his lines he only goes without what's cut to them.
        let lines = Bundle.main.url(forResource: "pet-cuts", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        let cuts = lines.flatMap { try? JSONDecoder().decode([String: [PetTailor.Cut?]].self, from: $0) } ?? [:]
        return PetDress(sheet: sheet, anchors: anchors.compactMapValues { $0 }, cuts: cuts)
    }()

    init?(sheet: CGImage, anchors: [String: Anchors], cuts: [String: [PetTailor.Cut?]]) {
        guard let cells = PetSheet.cut(sheet, columns: 6, rows: 4) else { return nil }
        pictures = cells.map { row in row.map { Self.trimmed($0) ?? $0 } }
        self.anchors = anchors
        self.cuts = cuts
        capeFromBehind = Self.fromBehind(pictures[2][Self.rainCape.column])
    }

    /// True when `animation` has its head marked in every frame of `count`.
    func covers(_ animation: PetAnimation, count: Int) -> Bool {
        anchors[String(describing: animation)]?.frames.count == count
    }

    func picture(_ item: Item, side: Bool) -> CGImage? {
        let row = (item.spot == .neck ? 2 : 0) + (side ? 1 : 0)
        guard pictures.indices.contains(row), pictures[row].indices.contains(item.column) else { return nil }
        return pictures[row][item.column]
    }

    /// His lines in frame `index` of `animation`, nil when he isn't seen from the side there.
    func cut(_ animation: PetAnimation, index: Int) -> PetTailor.Cut? {
        guard let frames = cuts[String(describing: animation)], frames.indices.contains(index) else { return nil }
        return frames[index]
    }

    /// Where the picture of `item` goes in frame `index` of `animation`, nil where it doesn't show (glasses
    /// on a sleeping dog, a hat under headphones, a bow tie from behind) or isn't a picture.
    func placement(_ item: Item, animation: PetAnimation, index: Int) -> (CGImage, Placement)? {
        guard let set = anchors[String(describing: animation)], set.frames.indices.contains(index) else { return nil }
        let frame = set.frames[index]
        let view = frame.view ?? set.view
        let side = view == "side"
        let flip = frame.flip ?? false
        if view == "back", item.hidesFromBehind { return nil }
        let target: [CGFloat]?
        switch item.spot {
        case .head: target = set.hats ? frame.head : nil
        case .eyes: target = set.glasses && view != "back" ? frame.eyes : nil
        case .neck: target = set.neck ? frame.neck : nil
        }
        guard let target, target.count == 2, let picture = picture(item, side: side) else { return nil }
        let image = view == "back" && item.column == Self.rainCape.column && item.spot == .neck ? capeFromBehind ?? picture : picture
        var size = CGSize(width: image.width, height: image.height)
        var turn = set.turn + (frame.turn ?? 0)
        var spot = CGPoint(x: target[0], y: target[1])
        var pivot = Self.attachPoint(item, size: size)
        if item.spot == .neck { turn *= side ? Self.neckTurn : Self.frontNeckTurn }
        if side {
            guard case .picture(let fit) = item.side else { return nil }
            size = CGSize(width: size.width * fit.scale, height: size.height * fit.scale)
            pivot = CGPoint(x: size.width * (flip ? 1 - fit.attach.x : fit.attach.x), y: size.height * fit.attach.y)
            let off = fit.offset.applying(CGAffineTransform(rotationAngle: turn * .pi / 180))
            spot.x += flip ? -off.x : off.x
            spot.y += off.y
            turn += fit.degrees
        }
        let rect = CGRect(origin: CGPoint(x: spot.x - pivot.x, y: spot.y - pivot.y), size: size)
        return (image, Placement(rect: rect, pivot: pivot, degrees: flip ? -turn : turn, mirrored: flip))
    }

    /// The point of the item that goes on the spot, from the front: a hat's brim (`cover` up from
    /// its bottom), the glasses' middle, the top of a neck piece (a bow tie's knot).
    static func attachPoint(_ item: Item, size: CGSize) -> CGPoint {
        switch item.spot {
        case .head: CGPoint(x: size.width / 2, y: size.height - item.cover)
        case .eyes: CGPoint(x: size.width / 2, y: size.height / 2)
        case .neck: CGPoint(x: size.width / 2, y: item.cover == 0 ? size.height / 2 : item.cover)
        }
    }

    /// Draws the outfit's pieces over frame `index`, whose `picture` fills `side` units of
    /// `context` from its origin (the bottom left).
    func draw(_ outfit: PetOutfit, over picture: CGImage, animation: PetAnimation, index: Int, side: CGFloat, in context: CGContext) {
        guard let set = anchors[String(describing: animation)], set.frames.indices.contains(index) else { return }
        let frame = set.frames[index], cut = cut(animation, index: index), flip = frame.flip == true
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: side / 256, y: side / 256)
        let phase = CGFloat(index) / CGFloat(set.frames.count)

        /// Cut to his lines, his head and ears once more over it.
        func tailored(_ piece: PetTailor.Piece, _ cut: PetTailor.Cut) {
            guard let tailor = PetTailor(cut: cut, phase: phase, wind: animation.wind) else { return }
            context.saveGState()
            defer { context.restoreGState() }
            if flip { context.concatenate(Self.mirror) }
            // His lines count from the top.
            context.concatenate(Self.fromTheTop)
            tailor.draw(piece, in: context)
            context.addPath(tailor.head)
            context.clip()
            context.concatenate(Self.fromTheTop)
            if flip { context.concatenate(Self.mirror) }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: 256, height: 256))
        }

        if outfit == .cape {
            if let cut {
                tailored(.cape(tied: set.neck), cut)
            } else if set.neck, let neck = frame.neck, neck.count == 2 {
                context.concatenate(Self.fromTheTop)
                let neck = CGPoint(x: neck[0], y: neck[1])
                if (frame.view ?? set.view) == "back" {
                    PetCape.back(neck: neck, phase: phase, in: context)
                } else {
                    PetCape.front(neck: neck, degrees: (set.turn + (frame.turn ?? 0)) * Self.frontNeckTurn, phase: phase, in: context)
                }
            }
            return
        }
        for item in Self.items(for: outfit) {
            if let cut, case .cut(let piece) = item.side {
                // With his nose on the ground his ears hide his neck, but not his back.
                if set.neck || piece == .coat { tailored(piece, cut) }
                continue
            }
            guard let (image, place) = placement(item, animation: animation, index: index) else { continue }
            let size = place.rect.size
            context.saveGState()
            // Placements count from the top left and turn clockwise; the context does neither.
            context.translateBy(x: place.rect.minX + place.pivot.x, y: 256 - place.rect.minY - place.pivot.y)
            context.rotate(by: -place.degrees * .pi / 180)
            context.translateBy(x: -place.pivot.x, y: place.pivot.y - size.height)
            if place.mirrored {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            if let cut, item.spot == .eyes, case .picture(let fit) = item.side {
                // The glasses' arm goes under his ear.
                let lens = size.width * fit.attach.x - fit.offset.x
                context.clip(to: CGRect(x: lens - cut.ear, y: -20, width: 200, height: size.height + 40))
            }
            context.draw(image, in: CGRect(origin: .zero, size: size))
            context.restoreGState()
        }
    }

    private static let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 256, ty: 0)
    private static let fromTheTop = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 256)

    /// The half of the raincoat without the buttons and its mirror image, closed up to his neck.
    private static func fromBehind(_ image: CGImage) -> CGImage? {
        let width = CGFloat(image.width), height = CGFloat(image.height), half = (width / 2 - 9).rounded(.down)
        guard half > 0, let context = CGContext(
            data: nil, width: Int(half) * 2, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for mirrored in [false, true] {
            context.saveGState()
            if mirrored {
                context.translateBy(x: half * 2, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            context.clip(to: CGRect(x: 0, y: 0, width: half, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            context.restoreGState()
        }
        // Behind the turned down collar, where it's open in front.
        context.setBlendMode(.destinationOver)
        let neck = CGMutablePath()
        neck.move(to: CGPoint(x: half * 0.52, y: height * 0.94))
        neck.addQuadCurve(to: CGPoint(x: half * 1.48, y: height * 0.94), control: CGPoint(x: half, y: height * 0.8))
        context.addPath(neck)
        context.setStrokeColor(PetTailor.line)
        context.setLineWidth(2.4)
        context.strokePath()
        neck.addLine(to: CGPoint(x: half, y: height * 0.5))
        neck.closeSubpath()
        context.addPath(neck)
        context.setFillColor(PetTailor.yellow)
        context.fillPath()
        return context.makeImage()
    }

    /// The item without the empty room around it.
    private static func trimmed(_ image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 20 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // A bitmap context's memory starts with the image's top row, as cropping counts.
        return image.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }
}

private extension PetAnimation {
    /// How much what hangs loose flies behind him: 0 hangs down, 1 streams back.
    var wind: CGFloat {
        switch self {
        case .run: 0.9
        case .jump: 0.7
        case .spin: 0.4
        case .walk, .carry: 0.25
        default: 0.05
        }
    }
}
