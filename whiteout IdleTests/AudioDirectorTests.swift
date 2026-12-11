import XCTest
@testable import whiteout_Idle

final class AudioDirectorTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "AudioDirectorTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func director(_ files: Set<String>) -> AudioDirector {
        AudioDirector(defaults: defaults, fileExists: { files.contains($0) })
    }

    func test_specFilePreferredOverLegacy() {
        let d = director(["sfx_ui_tap.wav", "tap.wav", "sfx_deliver.wav", "delivery.wav"])
        XCTAssertEqual(d.fileName(for: .tap), "sfx_ui_tap.wav")
        XCTAssertEqual(d.fileName(for: .delivery), "sfx_deliver.wav")
    }

    func test_fallsBackToLegacyWhenSpecMissing() {
        let d = director(["tap.wav", "upgrade.wav", "crackle.wav"])
        XCTAssertEqual(d.fileName(for: .tap), "tap.wav")
        XCTAssertEqual(d.fileName(for: .upgrade), "upgrade.wav")
        XCTAssertEqual(d.fileName(for: .chop), "tap.wav")
        XCTAssertEqual(d.fileName(for: .crackle), "crackle.wav")
    }

    func test_missingEverywhereIsNil() {
        let d = director([])
        for cue in SoundCue.allCases { XCTAssertNil(d.fileName(for: cue), cue.rawValue) }
    }

    func test_variantsResolveAndClamp() {
        let files: Set<String> = ["sfx_chop_01.wav", "sfx_chop_02.wav", "sfx_chop_03.wav"]
        let d = director(files)
        XCTAssertEqual(d.fileName(for: .chop, variant: 2), "sfx_chop_02.wav")
        XCTAssertEqual(d.fileName(for: .chop, variant: 9), "sfx_chop_03.wav")
        var seen = Set<String>()
        for _ in 0..<200 { if let f = d.fileName(for: .chop) { seen.insert(f) } }
        XCTAssertEqual(seen, files)
    }

    func test_everyP0SpecFileIsMapped() {
        // ASSET_SPEC §8.8 P0 one-shots; amb_camp_loop is the ambience.
        let p0 = ["sfx_ui_tap", "sfx_step_snow_01", "sfx_deliver", "sfx_fire_whoosh", "sfx_pad_complete",
                  "sfx_chop_01", "sfx_swing", "sfx_cash_pickup", "sfx_pad_tick", "sfx_bear_growl",
                  "sfx_bear_hit", "sfx_horn"]
        let d = director(Set(p0.map { $0 + ".wav" }))
        let mapped = Set(SoundCue.allCases.compactMap { d.fileName(for: $0, variant: 1) })
        XCTAssertEqual(mapped, Set(p0.map { $0 + ".wav" }))
    }

    func test_bundleShipsDrop04() {
        for name in ["sfx_horn.wav", "sfx_chop_03.wav", "sfx_step_snow_02.wav", "amb_camp_loop.m4a"] {
            XCTAssertTrue(AudioDirector.bundleHasFile(name), name)
        }
    }

    func test_soundToggleAndThrottle() {
        let d = director(["sfx_pad_tick.wav"])
        XCTAssertEqual(d.fileToPlay(.padTick, now: 20), "sfx_pad_tick.wav")
        XCTAssertNil(d.fileToPlay(.padTick, now: 20.05), "inside the 0.1 s throttle")
        XCTAssertEqual(d.fileToPlay(.padTick, now: 20.2), "sfx_pad_tick.wav")
        defaults.set(false, forKey: AudioDirector.soundKey)
        XCTAssertNil(d.fileToPlay(.padTick, now: 30), "sound toggle off")
    }
}
