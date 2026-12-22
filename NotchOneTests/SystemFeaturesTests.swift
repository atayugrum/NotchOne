import Testing
@testable import NotchOne

@MainActor
struct SystemFeaturesTests {
    @Test func aMissingFeatureIsListed() {
        let features = SystemFeatures()
        #expect(!features.missing.contains(.nowPlayingEverywhere))
        features.hasMediaRemote = false
        #expect(features.missing.contains(.nowPlayingEverywhere))
        #expect(!features.has(.nowPlayingEverywhere))
    }

    /// Fails on a macOS that dropped one of them: the reason to know before a release.
    @Test func thisMacOSStillHasWhatNotchOneUses() {
        #expect(SystemFeatures().missing.isEmpty)
    }
}
