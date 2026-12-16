import Foundation

/// Runs a body that may ask for itself while it runs (a settings write inside it posts a
/// change that calls back at once). The nested request doesn't run inside: it becomes one
/// more pass after the current one, so the body never overlaps itself.
@MainActor
final class ReentrySafeRunner {
    private var isRunning = false
    private var needsAnotherPass = false

    func run(_ body: () -> Void) {
        if isRunning { needsAnotherPass = true; return }
        isRunning = true
        defer { isRunning = false }
        repeat {
            needsAnotherPass = false
            body()
        } while needsAnotherPass
    }
}
