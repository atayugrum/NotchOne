import Foundation

// Runs the tests inside NotchOne without Xcode: an older macOS only has an older Xcode, whose
// Swift Testing doesn't know what Xcode 27 compiled the tests against. Loaded into the app, this
// opens the test bundle and calls the entry point Swift Testing has for other tools
// (Documentation/ABI/TestContent.md in swiftlang/swift-testing), as `swift test` does.

typealias EntryPoint = @convention(thin) @Sendable (
    _ configurationJSON: UnsafeRawBufferPointer?,
    _ recordHandler: @escaping @Sendable (_ recordJSON: UnsafeRawBufferPointer) -> Void
) async throws -> Bool

private func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data("run-tests: \(message)\n".utf8))
    exit(70)
}

@_cdecl("notchone_run_tests")
public func runTests() {
    guard let path = ProcessInfo.processInfo.environment["NOTCHONE_TEST_BUNDLE"] else { return }
    guard let bundle = Bundle(path: path), let binary = bundle.executablePath else { stop("no test bundle at \(path)") }
    guard dlopen(binary, RTLD_NOW | RTLD_GLOBAL) != nil else { stop(String(cString: dlerror())) }
    typealias GetEntryPoint = @convention(c) () -> UnsafeRawPointer
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "swt_abiv0_getEntryPoint") else {
        stop("Swift Testing isn't loaded")
    }
    let entryPoint = unsafeBitCast(unsafeBitCast(symbol, to: GetEntryPoint.self)(), to: EntryPoint.self)
    Task.detached {
        do {
            let passed = try await entryPoint(nil) { _ in }
            exit(passed ? EXIT_SUCCESS : EXIT_FAILURE)
        } catch {
            stop("\(error)")
        }
    }
}
