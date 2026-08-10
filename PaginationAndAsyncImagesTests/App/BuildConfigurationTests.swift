import Foundation
import Testing

/// `IPHONEOS_DEPLOYMENT_TARGET` has no representation in code, so a build-setting
/// regression (for example an Xcode upgrade rewriting the project-level value) would
/// otherwise only be noticed by a user on an unsupported device.
///
/// Unit tests run hosted inside the app under test, so `Bundle.main` is the built
/// `PaginationAndAsyncImages.app`, not the test bundle.
@Suite("BuildConfiguration")
struct BuildConfigurationTests {
    @Test("minimum OS version matches the specification")
    func minimumOSVersionMatchesSpecification() {
        let minimumOSVersion = Bundle.main.infoDictionary?["MinimumOSVersion"] as? String
        #expect(minimumOSVersion == "18.0")
    }

    @Test("marketing version matches the educational release")
    func marketingVersionMatchesEducationalRelease() {
        let marketingVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        #expect(marketingVersion == "0.1")
    }
}
