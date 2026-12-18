import AppKit

/// Something Pasha can stand on: the floor (above the Dock), or the top edge of a window
/// where nothing in front covers it. AppKit coordinates (origin bottom-left).
struct PetLedge: Equatable, Sendable {
    /// The window's number, or `PetLedge.floor`.
    let id: Int
    let minX: CGFloat
    let maxX: CGFloat
    let y: CGFloat

    static let floor = 0

    var isFloor: Bool { id == Self.floor }
    var width: CGFloat { maxX - minX }
}

/// Pure rules for where Pasha can stand, kept apart so they can be tested.
enum PetSurfaceLogic {
    /// A window's top edge counts where it isn't covered by a window in front of it, it's
    /// wide enough to stand on, and there's room for him above it under the menu bar.
    /// `windows` front to back.
    static func ledges(floorY: CGFloat, screen: CGRect, windows: [(id: Int, frame: CGRect)],
                       petSize: CGFloat, minWidth: CGFloat = 56) -> [PetLedge] {
        var result = [PetLedge(id: PetLedge.floor, minX: screen.minX, maxX: screen.maxX, y: floorY)]
        for (index, window) in windows.enumerated() {
            let top = window.frame.maxY
            // Room for his head under the top of the usable screen, and above the floor.
            guard top + petSize * 0.9 <= screen.maxY, top > floorY + petSize * 0.5 else { continue }
            var pieces = [(max(window.frame.minX, screen.minX), min(window.frame.maxX, screen.maxX))]
            for front in windows[..<index] where front.frame.minY <= top && top < front.frame.maxY {
                pieces = pieces.flatMap { piece in subtract(piece, (front.frame.minX, front.frame.maxX)) }
            }
            for piece in pieces where piece.1 - piece.0 >= minWidth {
                result.append(PetLedge(id: window.id, minX: piece.0, maxX: piece.1, y: top))
            }
        }
        return result
    }

    /// What holds him up with his middle at `x` and paws at `y`: the highest ledge under his
    /// paws (a little slack, so standing on one counts).
    static func support(x: CGFloat, y: CGFloat, in ledges: [PetLedge], slack: CGFloat = 2) -> PetLedge? {
        ledges.filter { $0.minX <= x && x <= $0.maxX && $0.y <= y + slack }.max { $0.y < $1.y }
    }

    /// A window top he could jump up to from (x, y): above him by a jump's height, near
    /// enough sideways and wide enough to land on. The nearest one.
    static func jumpTarget(x: CGFloat, y: CGFloat, in ledges: [PetLedge], petSize: CGFloat,
                           maxRise: CGFloat = 170, maxReach: CGFloat = 260) -> PetLedge? {
        ledges
            .filter { !$0.isFloor && $0.y - y >= 30 && $0.y - y <= maxRise && $0.width >= petSize * 0.9 }
            .filter { abs(closest(x, in: $0) - x) <= maxReach }
            .min { abs(closest(x, in: $0) - x) < abs(closest(x, in: $1) - x) }
    }

    /// The nearest point of `ledge` to `x` where his middle can stand (a little in from its ends).
    static func closest(_ x: CGFloat, in ledge: PetLedge, margin: CGFloat = 24) -> CGFloat {
        let low = ledge.minX + margin, high = max(low, ledge.maxX - margin)
        return min(max(x, low), high)
    }

    private static func subtract(_ piece: (CGFloat, CGFloat), _ cut: (CGFloat, CGFloat)) -> [(CGFloat, CGFloat)] {
        guard cut.1 > piece.0, cut.0 < piece.1 else { return [piece] }
        var out: [(CGFloat, CGFloat)] = []
        if cut.0 > piece.0 { out.append((piece.0, cut.0)) }
        if cut.1 < piece.1 { out.append((cut.1, piece.1)) }
        return out
    }
}

/// The ledges on a screen right now: the floor and the other apps' windows (their frames
/// only; no permission needed for that).
@MainActor
enum PetSurfaces {
    /// The ledges, and each window's frame by number (to carry him along when his moves).
    static func ledges(on screen: NSScreen, petSize: CGFloat) -> (ledges: [PetLedge], frames: [Int: CGRect]) {
        let visible = screen.visibleFrame
        // The floor: just above the Dock where it is on this screen, else the bottom.
        let floorY = visible.minY
        guard let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return ([PetLedge(id: PetLedge.floor, minX: visible.minX, maxX: visible.maxX, y: floorY)], [:]) }
        let own = ProcessInfo.processInfo.processIdentifier
        var windows: [(id: Int, frame: CGRect)] = []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != own,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let number = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let w = bounds["Width"], let h = bounds["Height"], w > 80, h > 60
            else { continue }
            // Window list frames have their origin top-left on the main screen.
            let frame = CGRect(x: bounds["X"] ?? 0, y: main.frame.maxY - (bounds["Y"] ?? 0) - h, width: w, height: h)
            guard frame.intersects(screen.frame) else { continue }
            windows.append((number, frame))
        }
        let ledges = PetSurfaceLogic.ledges(floorY: floorY, screen: visible, windows: windows, petSize: petSize)
        return (ledges, Dictionary(windows.map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first }))
    }
}
