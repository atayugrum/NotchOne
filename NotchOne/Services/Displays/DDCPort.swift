import Foundation

/// Which VCP writes still have to reach the monitor. Only the newest value per code is
/// kept, and a value the monitor already has is never sent again: dragging a slider or
/// holding a key turns into a few writes instead of dozens, sparing the monitor's NVRAM.
struct WriteCoalescer: Equatable {
    private(set) var pending: [UInt8: UInt16] = [:]
    private(set) var known: [UInt8: UInt16] = [:]

    var hasPending: Bool { !pending.isEmpty }

    mutating func submit(_ code: UInt8, value: UInt16) {
        pending[code] = value
    }

    /// A value read from (or confirmed by) the monitor.
    mutating func remember(_ code: UInt8, value: UInt16) {
        known[code] = value
    }

    /// The writes to send now, in a stable order; they count as known from here on.
    mutating func take() -> [(code: UInt8, value: UInt16)] {
        let due = pending
            .filter { known[$0.key] != $0.value }
            .sorted { $0.key < $1.key }
            .map { (code: $0.key, value: $0.value) }
        pending.removeAll()
        due.forEach { known[$0.code] = $0.value }
        return due
    }

    /// How long to wait before the next batch, so writes are at least `interval` apart.
    static func delay(sinceLastWrite elapsed: TimeInterval?, interval: TimeInterval) -> TimeInterval {
        guard let elapsed else { return 0 }
        return max(0, interval - elapsed)
    }
}

/// One display's DDC line: reads and writes run one at a time on a private queue, and
/// writes are coalesced and spaced out (see `WriteCoalescer`).
final class DDCPort: @unchecked Sendable {
    /// At most ~8 writes a second per monitor, whatever the input rate.
    static let minimumInterval: TimeInterval = 0.12

    private let channel: DDCChannel
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var coalescer = WriteCoalescer()
    private var drainScheduled = false
    private var lastWrite: Date?

    init(endpoint: DDCChannel.Endpoint) {
        channel = endpoint.channel
        queue = DispatchQueue(label: "com.atayug.notchone.ddc.\(endpoint.serial)", qos: .userInitiated)
    }

    func read(_ code: VCPCode) async -> VCPValue? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                let value = channel.read(code.rawValue)
                if let value { lock.withLock { coalescer.remember(code.rawValue, value: value.current) } }
                continuation.resume(returning: value)
            }
        }
    }

    func capabilities() async -> String? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: channel.capabilities()) }
        }
    }

    /// A one-off command (input switch): always sent, queued behind earlier I/O, and not
    /// coalesced, since the monitor may have changed it by its own buttons.
    func send(_ code: VCPCode, value: UInt16) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                let sent = channel.write(code.rawValue, value: value)
                lock.withLock { coalescer.remember(code.rawValue, value: value) }
                continuation.resume(returning: sent)
            }
        }
    }

    func write(_ code: VCPCode, value: UInt16) {
        lock.withLock {
            coalescer.submit(code.rawValue, value: value)
            scheduleDrainLocked()
        }
    }

    private func scheduleDrainLocked() {
        guard !drainScheduled else { return }
        drainScheduled = true
        let delay = WriteCoalescer.delay(
            sinceLastWrite: lastWrite.map { Date().timeIntervalSince($0) },
            interval: Self.minimumInterval
        )
        queue.asyncAfter(deadline: .now() + delay) { [self] in drain() }
    }

    private func drain() {
        let batch = lock.withLock { coalescer.take() }
        for write in batch {
            channel.write(write.code, value: write.value)
        }
        lock.withLock {
            if !batch.isEmpty { lastWrite = Date() }
            drainScheduled = false
            if coalescer.hasPending { scheduleDrainLocked() }
        }
    }
}
