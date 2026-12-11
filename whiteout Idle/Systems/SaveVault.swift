//
//  SaveVault.swift
//  whiteout Idle
//
//  A5 save-data safety. Every `arcade.*` UserDefaults key is snapshotted to
//  `Application Support/saves/slot_{0,1,2}.json` (atomic write, SHA-256 over
//  the payload, rotating slots). On launch, if the core keys are missing or
//  invalid and a valid snapshot exists, the snapshot is restored and
//  `save_restored` is logged. The vault never overwrites a valid live save.
//

import CryptoKit
import Foundation

final class SaveVault {
    static let shared = SaveVault(
        defaults: .standard,
        directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("saves", isDirectory: true))

    static let keyPrefix = "arcade."
    static let slotCount = 3
    static let formatVersion = 1
    /// Purchase state is never restored from (or written to) a snapshot; the
    /// store receipt is the source of truth (TASKS A5 step 5, A13).
    static let untrustedPrefixes = ["arcade.iap."]
    static let moneyKey = "arcade.money"
    static let stepKey = "arcade.step"

    let defaults: UserDefaults
    let directory: URL

    nonisolated deinit {}

    init(defaults: UserDefaults, directory: URL) {
        self.defaults = defaults
        self.directory = directory
    }

    // MARK: File format

    /// One slot file. `payload` is the exact JSON text that `sha256` covers,
    /// so verification never depends on re-encoding.
    struct Snapshot: Codable, Equatable {
        var version: Int
        var sequence: Int
        var savedAt: Double
        var sha256: String
        var payload: String
    }

    /// A tagged, lossless UserDefaults value. Doubles and dates use Swift's
    /// shortest round-trip decimal form; data and other property-list values
    /// are base64.
    struct Value: Codable, Equatable {
        var t: String
        var v: String
    }

    func slotURL(_ index: Int) -> URL {
        directory.appendingPathComponent("slot_\(index).json")
    }

    // MARK: Encoding

    static func isTrusted(_ key: String) -> Bool {
        key.hasPrefix(keyPrefix) && !untrustedPrefixes.contains { key.hasPrefix($0) }
    }

    static func encode(_ object: Any) -> Value? {
        if let number = object as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return Value(t: "b", v: number.boolValue ? "1" : "0") }
            if CFNumberIsFloatType(number) { return Value(t: "d", v: "\(number.doubleValue)") }
            return Value(t: "i", v: "\(number.int64Value)")
        }
        if let string = object as? String { return Value(t: "s", v: string) }
        if let date = object as? Date { return Value(t: "date", v: "\(date.timeIntervalSinceReferenceDate)") }
        if let data = object as? Data { return Value(t: "data", v: data.base64EncodedString()) }
        guard PropertyListSerialization.propertyList(object, isValidFor: .binary),
              let data = try? PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        else { return nil }
        return Value(t: "plist", v: data.base64EncodedString())
    }

    static func decode(_ value: Value) -> Any? {
        switch value.t {
        case "b": return value.v == "1"
        case "d": return Double(value.v)
        case "i": return Int64(value.v).map { Int($0) }
        case "s": return value.v
        case "date": return Double(value.v).map { Date(timeIntervalSinceReferenceDate: $0) }
        case "data": return Data(base64Encoded: value.v)
        case "plist":
            guard let data = Data(base64Encoded: value.v) else { return nil }
            return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        default: return nil
        }
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The core keys a playable save must have: non-negative integer money and
    /// a core step inside the build list.
    static func coreKeysValid(money: Any?, step: Any?) -> Bool {
        guard let m = money as? NSNumber, CFGetTypeID(m) != CFBooleanGetTypeID(), !CFNumberIsFloatType(m),
              m.int64Value >= 0 else { return false }
        guard let s = step as? NSNumber, CFGetTypeID(s) != CFBooleanGetTypeID(), !CFNumberIsFloatType(s),
              (0...Tuning.steps.count).contains(s.intValue) else { return false }
        return true
    }

    func liveCoreKeysValid() -> Bool {
        Self.coreKeysValid(money: defaults.object(forKey: Self.moneyKey), step: defaults.object(forKey: Self.stepKey))
    }

    // MARK: Snapshot

    /// The trusted `arcade.*` keys as tagged values (unencodable values are skipped).
    func currentValues() -> [String: Value] {
        var values: [String: Value] = [:]
        for (key, object) in defaults.dictionaryRepresentation() where Self.isTrusted(key) {
            if let value = Self.encode(object) { values[key] = value }
        }
        return values
    }

    /// Writes the live keys to the next slot. Returns the snapshot written, or
    /// nil if there was nothing worth saving (no valid core keys) or the write
    /// failed.
    @discardableResult
    func snapshot(now: Date = Date()) -> Snapshot? {
        guard liveCoreKeysValid() else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let payloadData = try? encoder.encode(currentValues()),
              let payload = String(data: payloadData, encoding: .utf8) else { return nil }
        let sequence = (readSlots().map(\.sequence).max() ?? 0) + 1
        let snap = Snapshot(version: Self.formatVersion, sequence: sequence,
                            savedAt: now.timeIntervalSince1970, sha256: Self.sha256Hex(payload), payload: payload)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snap)
            try data.write(to: slotURL(sequence % Self.slotCount), options: [.atomic])
            return snap
        } catch {
            #if DEBUG
            print("WI_SAVE snapshot_failed \(error.localizedDescription)")
            #endif
            return nil
        }
    }

    /// Every slot that decodes (checksum not yet verified).
    func readSlots() -> [Snapshot] {
        (0..<Self.slotCount).compactMap { index in
            guard let data = try? Data(contentsOf: slotURL(index)) else { return nil }
            return try? JSONDecoder().decode(Snapshot.self, from: data)
        }
    }

    /// The payload of a slot that passes version, checksum and core-key checks.
    static func verifiedValues(_ snap: Snapshot) -> [String: Value]? {
        guard snap.version == formatVersion, sha256Hex(snap.payload) == snap.sha256,
              let values = try? JSONDecoder().decode([String: Value].self, from: Data(snap.payload.utf8)),
              coreKeysValid(money: values[moneyKey].flatMap(decode), step: values[stepKey].flatMap(decode))
        else { return nil }
        return values
    }

    /// The newest slot that verifies; corrupt or mismatched slots are skipped.
    func latestValid() -> (snapshot: Snapshot, values: [String: Value])? {
        readSlots()
            .sorted { $0.sequence > $1.sequence }
            .lazy
            .compactMap { snap in Self.verifiedValues(snap).map { (snap, $0) } }
            .first
    }

    // MARK: Restore

    /// Launch check. Restores only when the live core keys are missing or
    /// invalid; a valid live save is never touched. Returns the restored
    /// snapshot, if any.
    @discardableResult
    func restoreIfNeeded(now: Date = Date()) -> Snapshot? {
        guard !liveCoreKeysValid(), let (snap, values) = latestValid() else { return nil }
        for key in defaults.dictionaryRepresentation().keys where Self.isTrusted(key) {
            defaults.removeObject(forKey: key)
        }
        for (key, value) in values where Self.isTrusted(key) {
            if let object = Self.decode(value) { defaults.set(object, forKey: key) }
        }
        let age = max(0, Int(now.timeIntervalSince1970 - snap.savedAt))
        Analytics.shared.track(event: "save_restored",
                               properties: ["sequence": "\(snap.sequence)", "keys": "\(values.count)",
                                            "age_seconds": "\(age)"])
        #if DEBUG
        print("WI_SAVE save_restored sequence=\(snap.sequence) keys=\(values.count) age_s=\(age)")
        #endif
        return snap
    }

    #if DEBUG
    /// `-resetSave` on the simulator must not be undone by a restore.
    func debugRemoveAllSlots() {
        for index in 0..<Self.slotCount { try? FileManager.default.removeItem(at: slotURL(index)) }
    }
    #endif
}
