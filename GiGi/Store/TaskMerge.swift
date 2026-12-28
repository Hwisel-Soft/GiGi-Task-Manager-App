import Foundation

/// Combines this device's tasks with iCloud's, task by task. The version the user changed last wins,
/// so a finished task can't be reopened by an older copy.
enum TaskMerge {
    /// IDs 1-10 are the sample tasks older versions started with. They are never added to iCloud's list.
    private static let firstRealId = 11

    /// `keepLocalOnTie` decides between two copies with the same user edit. Pass true when sending to
    /// iCloud, so changes the app makes itself (age, rollover) are included.
    static func merge(local: [GTask], cloud: [GTask], keepLocalOnTie: Bool) -> [GTask] {
        let localById = Dictionary(local.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let cloudIds = Set(cloud.map(\.id))
        let shared = cloud.map { c -> GTask in
            guard let l = localById[c.id] else { return c }
            let lt = l.modifiedAt ?? 0, ct = c.modifiedAt ?? 0
            return lt > ct || (lt == ct && keepLocalOnTie) ? l : c
        }
        return shared + local.filter { !cloudIds.contains($0.id) && $0.id >= firstRealId }
    }

    /// True if this device has a task or an edit that iCloud's copy lacks.
    static func hasNews(local: [GTask], cloud: [GTask]) -> Bool {
        let stamps = Dictionary(cloud.map { ($0.id, $0.modifiedAt ?? 0) }, uniquingKeysWith: { a, _ in a })
        return local.contains { t in
            guard let c = stamps[t.id] else { return t.id >= firstRealId }
            return (t.modifiedAt ?? 0) > c
        }
    }
}
