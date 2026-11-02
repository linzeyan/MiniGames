import Foundation
@testable import SmallGame

/// In-memory stand-in for iCloud so tests never touch a real container.
final class FakeCloud: KeyValueSyncStore {
    var values: [String: Int64] = [:]
    var blobs: [String: Data] = [:]
    private(set) var synchronizeCount = 0

    func longLong(forKey key: String) -> Int64 { values[key] ?? 0 }
    func set(_ value: Int64, forKey key: String) { values[key] = value }
    func data(forKey key: String) -> Data? { blobs[key] }
    func set(_ data: Data?, forKey key: String) { blobs[key] = data }
    func removeObject(forKey key: String) {
        values[key] = nil
        blobs[key] = nil
    }
    @discardableResult func synchronize() -> Bool {
        synchronizeCount += 1
        return true
    }
}
