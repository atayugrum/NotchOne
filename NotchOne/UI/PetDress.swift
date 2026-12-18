import AppKit
import SwiftUI

/// Pasha's clothes in every pose: each item drawn on its own (pet-accessories) and put on
/// his head, eyes or neck in every frame, from where those are in the smoother art
/// (pet-anchors.json, made by following his head through each animation). A cell is 256 units.
struct PetDress {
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
    }

    static let rainHat = Item(column: 0, spot: .head, cover: 30)
    static let beanie = Item(column: 1, spot: .head, cover: 26)
    static let partyHat = Item(column: 2, spot: .head, cover: 12)
    static let sunglasses = Item(column: 3, spot: .eyes, cover: 0, hidesFromBehind: true)
    static let bandana = Item(column: 0, spot: .neck, cover: 4, hidesFromBehind: true)
    static let bowTie = Item(column: 1, spot: .neck, cover: 0, hidesFromBehind: true)
    static let scarf = Item(column: 2, spot: .neck, cover: 10)
    static let rainCape = Item(column: 3, spot: .neck, cover: 6)

    /// What each outfit is made of, the neck first so a hat brim sits over a collar.
    static func items(for outfit: PetOutfit) -> [Item] {
        switch outfit {
        case .raincoat: [rainCape, rainHat]
        case .sunglasses: [sunglasses]
        case .winter: [scarf, beanie]
        case .partyHat: [partyHat]
        case .bandana: [bandana]
        case .bowTie: [bowTie]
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
    /// turns about (in the picture's own units) and by how much, and whether it's mirrored.
    struct Placement: Equatable {
        let rect: CGRect
        let pivot: CGPoint
        let degrees: CGFloat
        let mirrored: Bool
    }

    private let pictures: [[CGImage]]   // [row][column], cropped to the item
    private let anchors: [String: Anchors]

    @MainActor static let shared: PetDress? = {
        guard let sheetURL = Bundle.main.url(forResource: "pet-accessories", withExtension: "webp")
                ?? Bundle.main.url(forResource: "pet-accessories", withExtension: "png"),
              let sheet = NSImage(contentsOf: sheetURL)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let anchorsURL = Bundle.main.url(forResource: "pet-anchors", withExtension: "json"),
              let data = try? Data(contentsOf: anchorsURL),
              let anchors = try? JSONDecoder().decode([String: Anchors?].self, from: data)
        else { return nil }
        return PetDress(sheet: sheet, anchors: anchors.compactMapValues { $0 })
    }()

    init?(sheet: CGImage, anchors: [String: Anchors]) {
        guard let cells = PetSheet.cut(sheet, columns: 6, rows: 4) else { return nil }
        pictures = cells.map { row in row.map { Self.trimmed($0) ?? $0 } }
        self.anchors = anchors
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

    /// Where `item` goes in frame `index` of `animation`, nil where it doesn't show (glasses
    /// on a sleeping dog, a hat under headphones, a bow tie from behind).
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
        guard let target, target.count == 2, let image = picture(item, side: side) else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let pivot = Self.attachPoint(item, size: size, side: side, flip: flip)
        let rect = CGRect(x: target[0] - pivot.x, y: target[1] - pivot.y, width: size.width, height: size.height)
        let degrees = (set.turn + (frame.turn ?? 0)) * (flip ? -1 : 1)
        return (image, Placement(rect: rect, pivot: pivot, degrees: degrees, mirrored: flip))
    }

    /// The point of the item that goes on the spot: a hat's brim (`cover` up from its bottom),
    /// the glasses' middle (the lens, from the side), the top of a neck piece (a bow tie's knot).
    static func attachPoint(_ item: Item, size: CGSize, side: Bool, flip: Bool) -> CGPoint {
        switch item.spot {
        case .head:
            return CGPoint(x: size.width / 2, y: size.height - item.cover)
        case .eyes:
            guard side else { return CGPoint(x: size.width / 2, y: size.height / 2) }
            let lens = size.height * 0.55
            return CGPoint(x: flip ? lens : size.width - lens, y: size.height / 2)
        case .neck:
            return CGPoint(x: size.width / 2, y: item.cover == 0 ? size.height / 2 : item.cover)
        }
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

/// The outfit's pieces drawn over one frame of Pasha, `height` points a side.
struct PetDressView: View {
    let dress: PetDress
    let outfit: PetOutfit
    let animation: PetAnimation
    let index: Int
    let height: CGFloat

    var body: some View {
        let scale = height / 256
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(PetDress.items(for: outfit).enumerated()), id: \.offset) { _, item in
                if let (image, place) = dress.placement(item, animation: animation, index: index) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: place.rect.width * scale, height: place.rect.height * scale)
                        .scaleEffect(x: place.mirrored ? -1 : 1, y: 1)
                        .rotationEffect(
                            .degrees(place.degrees),
                            anchor: UnitPoint(x: place.pivot.x / place.rect.width, y: place.pivot.y / place.rect.height)
                        )
                        .offset(x: place.rect.minX * scale, y: place.rect.minY * scale)
                }
            }
        }
        .frame(width: height, height: height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}
