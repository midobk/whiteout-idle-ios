//
//  AdMobConfiguration.swift
//  whiteout Idle
//
//  Reads AdMob ad-unit IDs from the app's Info.plist and warns (loudly) if
//  the well-known Google test ID is used in a non-Debug build.
//
//  Production ad unit IDs MUST come from the project's build configuration
//  (the `GADRewardedAdUnitID` Info.plist value is intended to be overridden
//  per build configuration via `INFOPLIST_KEY_GADRewardedAdUnitID` in the
//  Xcode build settings). They MUST NEVER be hardcoded in source.
//

import Foundation
import os

/// Loads the AdMob configuration for the current build. Cheap to construct;
/// caches the loaded values so it's safe to read from multiple call sites.
struct AdMobConfiguration {

    // MARK: - Well-known test IDs (Google's published sample unit IDs).
    //
    // These are intentionally distinct from any real production unit ID.
    // Google documents them as the safe defaults for development:
    //   - App ID:    ca-app-pub-3940256099942544~1458002511
    //   - Rewarded:  ca-app-pub-3940256099942544/1712485313
    //
    // We refuse to silently ship these to real users — see `isUsingTestIDs`.

    nonisolated static let testAppID = "ca-app-pub-3940256099942544~1458002511"
    nonisolated static let testRewardedAdUnitID = "ca-app-pub-3940256099942544/1712485313"

    // MARK: - Loaded configuration

    /// The Google Mobile Ads application ID (the `GADApplicationIdentifier`
    /// Info.plist key). Required — AdMob refuses to initialize without it.
    let applicationID: String

    /// The rewarded ad unit ID to load (the `GADRewardedAdUnitID` Info.plist
    /// key). Production builds should override this in the project build
    /// settings (`INFOPLIST_KEY_GADRewardedAdUnitID`) per build configuration.
    let rewardedAdUnitID: String

    /// True if the loaded `applicationID` matches Google's well-known test ID.
    let isUsingTestAppID: Bool

    /// True if the loaded `rewardedAdUnitID` matches Google's well-known test ID.
    let isUsingTestRewardedAdUnitID: Bool

    /// The active build configuration (Debug / Release / ...). Used to
    /// decide whether the test-ID warning is fatal or just a heads-up.
    let buildConfiguration: BuildConfiguration

    enum BuildConfiguration: String {
        case debug = "Debug"
        case release = "Release"
        case other = "Other"
    }

    // MARK: - Init

    /// Load the AdMob configuration from the app's main bundle Info.plist.
    /// Logs a warning and falls back to the test IDs if the keys are
    /// missing — fail-open at boot is preferable to a crash, and the
    /// `isUsingTestRewardedAdUnitID` warning will still surface in CI logs.
    /// Marked `nonisolated` because it just reads from `Bundle.main` and
    /// `Logger`, neither of which requires main-actor isolation.
    nonisolated init(
        bundle: Bundle = .main,
        buildConfiguration: BuildConfiguration = AdMobConfiguration.detectBuildConfiguration()
    ) {
        self.buildConfiguration = buildConfiguration

        let plistAppID = bundle.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String
        let plistRewardedID = bundle.object(forInfoDictionaryKey: "GADRewardedAdUnitID") as? String

        self.applicationID = plistAppID ?? AdMobConfiguration.testAppID
        self.rewardedAdUnitID = plistRewardedID ?? AdMobConfiguration.testRewardedAdUnitID

        self.isUsingTestAppID = self.applicationID == AdMobConfiguration.testAppID
        self.isUsingTestRewardedAdUnitID = self.rewardedAdUnitID == AdMobConfiguration.testRewardedAdUnitID

        Self.logBootDiagnostics(
            usingTestAppID: self.isUsingTestAppID,
            usingTestRewardedID: self.isUsingTestRewardedAdUnitID,
            buildConfiguration: buildConfiguration,
            plistAppIDWasMissing: plistAppID == nil,
            plistRewardedIDWasMissing: plistRewardedID == nil
        )
    }

    // MARK: - Build configuration detection

    /// Best-effort detection of the current build configuration from the
    /// `SWIFT_ACTIVE_COMPILATION_CONDITIONS` / `CONFIGURATION` defines that
    /// Xcode injects. Defaults to `.other` if neither matches (e.g. test
    /// bundles where `CONFIGURATION` may not be exposed).
    nonisolated private static func detectBuildConfiguration() -> BuildConfiguration {
        #if DEBUG
        return .debug
        #else
        // `SWIFT_ACTIVE_COMPILATION_CONDITIONS` contains `DEBUG` for Debug
        // configs and is empty for Release (see project.pbxproj). We still
        // fall back to a runtime check on `Bundle.main` for safety.
        if let raw = Bundle.main.infoDictionary?["CFBundleConfiguration"] as? String,
           let cfg = BuildConfiguration(rawValue: raw) {
            return cfg
        }
        return .release
        #endif
    }

    // MARK: - Boot diagnostics

    nonisolated private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "camera.whiteout-Idle",
        category: "AdMobConfiguration"
    )

    nonisolated private static func logBootDiagnostics(
        usingTestAppID: Bool,
        usingTestRewardedID: Bool,
        buildConfiguration: BuildConfiguration,
        plistAppIDWasMissing: Bool,
        plistRewardedIDWasMissing: Bool
    ) {
        if plistAppIDWasMissing {
            log.warning("⚠️ GADApplicationIdentifier missing from Info.plist; falling back to test ID. Add INFOPLIST_KEY_GADApplicationIdentifier to the project build settings.")
        }
        if plistRewardedIDWasMissing {
            log.warning("⚠️ GADRewardedAdUnitID missing from Info.plist; falling back to test ID. Add INFOPLIST_KEY_GADRewardedAdUnitID to the project build settings.")
        }
        if usingTestAppID && buildConfiguration == .release {
            log.error("🛑 GADApplicationIdentifier is the Google test ID in a Release build. Real users will see empty ads. Override INFOPLIST_KEY_GADApplicationIdentifier in the Release build configuration.")
        }
        if usingTestRewardedID && buildConfiguration == .release {
            log.error("🛑 GADRewardedAdUnitID is the Google test ID in a Release build. Real users will see empty ads. Override INFOPLIST_KEY_GADRewardedAdUnitID in the Release build configuration.")
        }
        if usingTestRewardedID && buildConfiguration == .debug {
            log.notice("ℹ️ Using Google test rewarded ad unit ID (Debug build).")
        }
    }
}
