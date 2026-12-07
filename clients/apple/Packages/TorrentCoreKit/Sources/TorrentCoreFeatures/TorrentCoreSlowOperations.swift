import Foundation
import TorrentCoreAPI

/// One `runtime.operation.slow` log entry: an operation that took at least its threshold (2 s for gate waits and
/// storage, 5 s for MonoTorrent, synchronization, and callbacks). Faster operations are not logged
/// (UI-001 slice 12).
public struct TorrentCoreSlowOperationSample: Hashable, Sendable {
    public var occurredAt: Date
    public var subsystem: String
    public var operation: String
    public var durationMilliseconds: Double

    public init(occurredAt: Date, subsystem: String, operation: String, durationMilliseconds: Double) {
        self.occurredAt = occurredAt
        self.subsystem = subsystem
        self.operation = operation
        self.durationMilliseconds = durationMilliseconds
    }

    /// Reads the details the Service writes (`RuntimeOperationDurationDiagnostics.RecordIfSlowAsync`); `nil` when
    /// they are missing or not in that shape.
    public init?(occurredAt: Date, detailsJSON: String?) {
        guard let data = detailsJSON?.data(using: .utf8),
              let details = try? JSONDecoder().decode(Details.self, from: data)
        else {
            return nil
        }
        self.init(
            occurredAt: occurredAt,
            subsystem: details.subsystem,
            operation: details.operation,
            durationMilliseconds: details.durationMilliseconds
        )
    }

    private struct Details: Decodable {
        let subsystem: String
        let operation: String
        let durationMilliseconds: Double

        /// The Service serializes these with their C# names.
        enum CodingKeys: String, CodingKey {
            case subsystem = "Subsystem"
            case operation = "Operation"
            case durationMilliseconds = "DurationMilliseconds"
        }
    }
}

/// One local clock hour of slow operations: how many, their average, and the longest.
public struct TorrentCoreSlowOperationHour: Hashable, Sendable, Identifiable {
    public var start: Date
    public var count: Int
    public var averageMilliseconds: Double
    public var longestMilliseconds: Double

    public var id: Date { start }

    public init(start: Date, count: Int, averageMilliseconds: Double, longestMilliseconds: Double) {
        self.start = start
        self.count = count
        self.averageMilliseconds = averageMilliseconds
        self.longestMilliseconds = longestMilliseconds
    }
}

/// The slow operations in the log for one date range, as the Dashboard graph shows them.
public struct TorrentCoreSlowOperationTimeline: Hashable, Sendable {
    /// The log event type the Service writes for a slow operation.
    public static let eventType = "runtime.operation.slow"

    public var samples: [TorrentCoreSlowOperationSample]
    /// Entries of this event type whose details could not be read; they are left out of the graph and counted here.
    public var unreadableEntryCount: Int

    public init(samples: [TorrentCoreSlowOperationSample], unreadableEntryCount: Int = 0) {
        self.samples = samples.sorted { $0.occurredAt < $1.occurredAt }
        self.unreadableEntryCount = unreadableEntryCount
    }

    public init(entries: [TorrentCoreActivityLogEntry]) {
        var samples: [TorrentCoreSlowOperationSample] = []
        var unreadable = 0
        for entry in entries where entry.eventType == Self.eventType {
            if let sample = TorrentCoreSlowOperationSample(occurredAt: entry.occurredAt, detailsJSON: entry.detailsJSON) {
                samples.append(sample)
            } else {
                unreadable += 1
            }
        }
        self.init(samples: samples, unreadableEntryCount: unreadable)
    }

    /// Every operation in the range, sorted, for the Operation picker.
    public var operations: [String] {
        Array(Set(samples.map(\.operation))).sorted()
    }

    /// The first and last entry in the range, or `nil` when there are none.
    public var coveredRange: ClosedRange<Date>? {
        guard let first = samples.first?.occurredAt, let last = samples.last?.occurredAt else {
            return nil
        }
        return first...last
    }

    /// The samples of one operation, or of all when `operation` is `nil`.
    public func samples(operation: String?) -> [TorrentCoreSlowOperationSample] {
        guard let operation else {
            return samples
        }
        return samples.filter { $0.operation == operation }
    }

    /// Each local clock hour that has slow operations, with its own count, average, and longest, oldest first.
    /// Hours without entries are left out: nothing slow was logged then.
    public func hours(operation: String?, calendar: Calendar = .current) -> [TorrentCoreSlowOperationHour] {
        var buckets: [Date: (count: Int, total: Double, longest: Double)] = [:]
        for sample in samples(operation: operation) {
            guard let start = calendar.dateInterval(of: .hour, for: sample.occurredAt)?.start else {
                continue
            }
            var bucket = buckets[start] ?? (0, 0, 0)
            bucket.count += 1
            bucket.total += sample.durationMilliseconds
            bucket.longest = max(bucket.longest, sample.durationMilliseconds)
            buckets[start] = bucket
        }
        return buckets
            .map { start, bucket in
                TorrentCoreSlowOperationHour(
                    start: start,
                    count: bucket.count,
                    averageMilliseconds: bucket.total / Double(bucket.count),
                    longestMilliseconds: bucket.longest
                )
            }
            .sorted { $0.start < $1.start }
    }
}
