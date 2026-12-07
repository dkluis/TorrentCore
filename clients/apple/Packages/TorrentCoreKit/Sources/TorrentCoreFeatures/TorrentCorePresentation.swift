import Foundation
import TorrentCoreAPI

public enum TorrentCoreTorrentCategoryFilter: Equatable, Hashable, Sendable {
    case all
    case uncategorized
    case category(String)
}

public struct TorrentCoreTorrentFilter: Equatable, Hashable, Sendable {
    public var searchText: String
    public var state: String?
    public var category: TorrentCoreTorrentCategoryFilter
    public var waitReason: String?

    public init(
        searchText: String = "",
        state: String? = nil,
        category: TorrentCoreTorrentCategoryFilter = .all,
        waitReason: String? = nil
    ) {
        self.searchText = searchText
        self.state = state
        self.category = category
        self.waitReason = waitReason
    }

    public func apply(
        to torrents: [TorrentCoreTorrentSummary]
    ) -> [TorrentCoreTorrentSummary] {
        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return torrents.filter { torrent in
            if !search.isEmpty,
               !(torrent.name ?? "").localizedCaseInsensitiveContains(search)
            {
                return false
            }
            if let state, !state.isEmpty, torrent.state.rawValue != state {
                return false
            }
            if let waitReason, !waitReason.isEmpty {
                if waitReason == "__not_waiting" {
                    guard torrent.waitReason == nil else { return false }
                } else if torrent.waitReason?.rawValue != waitReason {
                    return false
                }
            }
            switch category {
            case .all:
                return true
            case .uncategorized:
                return (torrent.categoryKey ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
            case let .category(category):
                return (torrent.categoryKey ?? "")
                    .localizedCaseInsensitiveCompare(category) == .orderedSame
            }
        }
    }
}

/// Rows per page in every Native table (Native UI Baseline, Tables; UI-001 slice 5).
public enum TorrentCoreTablePageSize: Int, CaseIterable, Codable, Hashable, Sendable {
    case twentyFive = 25
    case fifty = 50
    case oneHundred = 100
    case twoHundredFifty = 250
    case oneThousand = 1_000
    case fiveThousand = 5_000

    public static let defaultValue = Self.twentyFive
}

public struct TorrentCoreTorrentPage<Value: Sendable>: Sendable {
    public let values: [Value]
    public let pageIndex: Int
    public let pageCount: Int
    public let totalCount: Int

    public init(
        values: [Value],
        pageIndex: Int,
        pageCount: Int,
        totalCount: Int
    ) {
        self.values = values
        self.pageIndex = pageIndex
        self.pageCount = pageCount
        self.totalCount = totalCount
    }
}

public enum TorrentCorePagination {
    public static func page<Value: Sendable>(
        _ values: [Value],
        index requestedIndex: Int,
        size: TorrentCoreTablePageSize
    ) -> TorrentCoreTorrentPage<Value> {
        let pageCount = max(1, Int(ceil(Double(values.count) / Double(size.rawValue))))
        let pageIndex = min(max(0, requestedIndex), pageCount - 1)
        let lowerBound = min(pageIndex * size.rawValue, values.count)
        let upperBound = min(lowerBound + size.rawValue, values.count)
        return TorrentCoreTorrentPage(
            values: Array(values[lowerBound..<upperBound]),
            pageIndex: pageIndex,
            pageCount: pageCount,
            totalCount: values.count
        )
    }
}

public struct TorrentCoreTorrentListItem: Identifiable, Hashable, Sendable {
    public let summary: TorrentCoreTorrentSummary

    public init(summary: TorrentCoreTorrentSummary) {
        self.summary = summary
    }

    public var id: String {
        if let torrentID = summary.torrentID {
            return torrentID.uuidString
        }
        return "missing-id|\(summary.addedAt.timeIntervalSince1970)|\(summary.name ?? "")"
    }

    public var torrentID: UUID? { summary.torrentID }
    public var name: String { summary.name ?? "Unnamed Torrent" }
    public var category: String { summary.categoryKey ?? "" }
    public var state: String { summary.state.rawValue }
    public var progress: Double { summary.progressPercent }
    public var downloadRate: Int64 { summary.downloadRateBytesPerSecond }
    public var uploadRate: Int64 { summary.uploadRateBytesPerSecond }
    public var peers: Int { summary.connectedPeerCount }
    public var reason: String { TorrentCoreDisplayFormatter.waitReason(summary.waitReason) }
    public var queuePosition: Int? { summary.queuePosition }
    public var priorityQueuePosition: Int? { summary.priorityQueuePosition }
    public var heldQueuePosition: Int? { summary.heldQueuePosition }
    public var queueSortValue: Int { summary.queuePosition ?? .min }
    public var priorityQueueSortValue: Int { summary.priorityQueuePosition ?? .min }
    public var heldQueueSortValue: Int { summary.heldQueuePosition ?? .min }
    public var wait: String {
        TorrentCoreDisplayFormatter.wait(
            summary.waitReason,
            queue: summary.queuePosition,
            priority: summary.priorityQueuePosition,
            held: summary.heldQueuePosition
        )
    }
    public var addedAt: Date { summary.addedAt }
}

public enum TorrentCoreDisplayFormatter {
    /// Shown for every missing value (Native UI Baseline, TVMaze NUI-056).
    public static let missing = "—"

    /// Sizes below half a kilobyte, zero included, show as missing: the smallest unit is KB (UI-001 slice 4).
    public static let smallestShownByteCount: Int64 = 500

    public static func bytes(_ value: Int64?) -> String {
        guard let value, value >= smallestShownByteCount else {
            return missing
        }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB, .usePB]
        return formatter.string(fromByteCount: value)
    }

    public static func rate(_ value: Int64) -> String {
        let size = bytes(value)
        return size == missing ? missing : "\(size)/s"
    }

    public static func percent(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + "%"
    }

    /// "TorrentCore Service <version> (<build>)", the build cut to 12 characters as the Dashboard shows it
    /// (UI-001 slice 10, TUI-042).
    public static func serviceIdentity(_ status: TorrentCoreHostStatus) -> String {
        let version = status.serviceVersion.flatMap { $0.isEmpty ? nil : $0 } ?? missing
        guard let build = status.serviceBuild, !build.isEmpty else {
            return "TorrentCore Service \(version)"
        }
        return "TorrentCore Service \(version) (\(build.prefix(12)))"
    }

    /// Local `yyyy-MM-dd HH:mm:ss`, 24-hour (Native UI Baseline, Dates and Times).
    public static func timestamp(_ value: Date?) -> String {
        guard let value else {
            return missing
        }
        return timestampText(value)
    }

    /// Local `yyyy-MM-dd HH:mm:ss` for a date that is present, as exports write it.
    public static func timestampText(_ value: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let style = Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: .current,
            calendar: calendar
        )
        return style.format(value)
    }

    /// `HH:mm:ss`; hours count on past 24 (`26:05:12`).
    public static func duration(seconds: Int64) -> String {
        guard seconds >= 0 else {
            return missing
        }
        let hours = seconds / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60
        return String(format: "%02lld:%02lld:%02lld", hours, minutes, remainder)
    }

    /// A stored code shown as words, display only: `automatic_cleanup` becomes "Automatic Cleanup",
    /// `ManualRemovalWithData` becomes "Manual Removal With Data", and `vpn` becomes "VPN".
    public static func codeWords(_ value: String?) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.caseInsensitiveCompare("Unknown") != .orderedSame else {
            return missing
        }
        var words: [String] = []
        var current = ""
        let characters = Array(trimmed)
        for (index, character) in characters.enumerated() {
            if character == "_" || character == "-" || character == "." || character.isWhitespace {
                if !current.isEmpty {
                    words.append(current)
                    current = ""
                }
                continue
            }
            if character.isUppercase, let last = current.last {
                let nextIsLowercase = index + 1 < characters.count && characters[index + 1].isLowercase
                if last.isLowercase || last.isNumber || (last.isUppercase && nextIsLowercase) {
                    words.append(current)
                    current = ""
                }
            }
            current.append(character)
        }
        if !current.isEmpty {
            words.append(current)
        }
        return words.map(displayWord).joined(separator: " ")
    }

    public static func state(_ value: TorrentCoreTorrentState) -> String {
        splitIdentifier(value.rawValue)
    }

    public static func wait(
        _ value: TorrentCoreWaitReason?,
        queue: Int?,
        priority: Int? = nil,
        held: Int? = nil
    ) -> String {
        var parts: [String] = []
        if let value {
            parts.append(waitReason(value))
        }
        if let priority {
            parts.append("Priority #\(priority)")
        }
        if let queue {
            parts.append(priority == nil ? "#\(queue)" : "Queue #\(queue)")
        }
        if let held {
            parts.append("Held #\(held)")
        }
        return parts.isEmpty ? missing : parts.joined(separator: " · ")
    }

    public static func waitReason(_ value: TorrentCoreWaitReason?) -> String {
        guard let value else { return "Not waiting" }
        return value == .automaticallyYieldedDownload
            ? "Automatically Yielded"
            : splitIdentifier(value.rawValue)
    }

    public static func category(_ key: String?) -> String {
        let value = (key ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "Uncategorized" : value
    }

    public static func splitIdentifier(_ value: String) -> String {
        guard !value.isEmpty else {
            return missing
        }
        var output = ""
        for character in value {
            if character.isUppercase, !output.isEmpty {
                output.append(" ")
            }
            output.append(character)
        }
        return output
    }

    public static func operatorValue(_ value: String?) -> String {
        guard let value else {
            return missing
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.caseInsensitiveCompare("Unknown") == .orderedSame
            ? missing
            : value
    }

    /// A log's details JSON indented, one key per line, keys and their order as the Service wrote them (UI-001
    /// slice 9, TUI-033). Nil when the text is not valid JSON, so the caller shows it as it is.
    public static func indentedJSON(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
        else {
            return nil
        }

        let characters = Array(text)
        var output = ""
        var depth = 0
        var isInString = false
        var isEscaped = false
        var index = 0

        func newline() {
            output.append("\n")
            output.append(String(repeating: "  ", count: depth))
        }

        func nextSignificant(after position: Int) -> Character? {
            var next = position + 1
            while next < characters.count, characters[next].isWhitespace {
                next += 1
            }
            return next < characters.count ? characters[next] : nil
        }

        while index < characters.count {
            let character = characters[index]
            if isInString {
                output.append(character)
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == "\"" {
                    isInString = false
                }
                index += 1
                continue
            }

            switch character {
            case "\"":
                isInString = true
                output.append(character)
            case "{", "[":
                let closing: Character = character == "{" ? "}" : "]"
                if nextSignificant(after: index) == closing {
                    output.append(character)
                    output.append(closing)
                    while characters[index] != closing {
                        index += 1
                    }
                } else {
                    output.append(character)
                    depth += 1
                    newline()
                }
            case "}", "]":
                depth -= 1
                newline()
                output.append(character)
            case ",":
                output.append(character)
                newline()
            case ":":
                output.append(": ")
            default:
                if !character.isWhitespace {
                    output.append(character)
                }
            }
            index += 1
        }
        return output
    }

    private static let acronyms: Set<String> = ["vpn"]

    private static func displayWord(_ word: String) -> String {
        let lowercased = word.lowercased()
        if acronyms.contains(lowercased) {
            return word.uppercased()
        }
        return word.prefix(1).uppercased() + word.dropFirst()
    }
}

public enum TorrentCoreCompletionCallbackPresentation {
    public static func feedbackSummary(
        _ feedback: TorrentCoreCompletionCallbackFeedback?
    ) -> String? {
        guard let feedback else {
            return nil
        }

        let displayMessage = (feedback.displayMessage ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !displayMessage.isEmpty {
            return displayMessage
        }

        let finalResult = (feedback.finalState ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return finalResult.isEmpty ? nil : finalResult
    }
}
