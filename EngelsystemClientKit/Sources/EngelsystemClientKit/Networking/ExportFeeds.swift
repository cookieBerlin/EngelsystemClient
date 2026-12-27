import Foundation

/// A list and where it came from: `isLimited` means the API refused it (403) and Engelsystem's older
/// export was read instead, which carries less detail (ADR 0016).
public struct FetchedList<Item: Sendable>: Sendable {
    public let items: [Item]
    public let isLimited: Bool

    public init(items: [Item], isLimited: Bool) {
        self.items = items
        self.isLimited = isLimited
    }

    /// The state to record for the function this list belongs to.
    public var featureState: FeatureState { isLimited ? .limited : .available }
}

/// Which lists "Test Connection" could only read through an older export (ADR 0016).
public struct ExportUse: Equatable, Sendable {
    public let shifts: Bool
    public let news: Bool

    /// The line shown after a successful test; nil when no export was needed.
    public var notice: String? {
        let lists: String
        switch (shifts, news) {
        case (true, true): lists = "Shifts and news"
        case (true, false): lists = "Shifts"
        case (false, true): lists = "News"
        case (false, false): return nil
        }
        return "No API access for this account. Fallback in use: \(lists) from the server's export, with less detail."
    }
}

/// One shift of `/shifts-json-export`. Only keys that upstream's `FeedController` documents as stable
/// (they serve the Fahrplan app) are read; everything else in the export may change at any time.
struct ExportedShift: Decodable {
    let shiftID: Int
    let title: String
    let description: String
    let link: String
    let shiftTypeID: Int
    let shiftTypeName: String
    let shiftTypeDescription: String
    let talkURL: String
    let locationID: Int
    let locationName: String
    let startDate: Date
    let endDate: Date

    enum CodingKeys: String, CodingKey {
        case shiftID = "SID"
        case title
        case description
        case link
        case shiftTypeID = "shifttype_id"
        case shiftTypeName = "shifttype_name"
        case shiftTypeDescription = "shifttype_description"
        case talkURL = "URL"
        case locationID = "RID"
        case locationName = "Name"
        case startDate = "start_date"
        case endDate = "end_date"
    }

    /// The same shift in the API's shape; the team is not part of the export.
    var shift: Shift {
        Shift(
            id: shiftID, name: title, description: description, startsAt: startDate, endsAt: endDate,
            location: Reference(id: locationID, name: locationName),
            shiftType: ShiftTypeReference(id: shiftTypeID, name: shiftTypeName, description: shiftTypeDescription),
            talkUrl: talkURL.isEmpty ? nil : talkURL,
            scheduleGuid: nil, createdAt: nil, updatedAt: nil, neededAngelTypes: [], url: link)
    }

    static func shifts(from data: Data) throws -> [Shift] {
        do {
            return try CodableHelper.jsonDecoder.decode([ExportedShift].self, from: data).map(\.shift)
        } catch let error as DecodingError {
            throw APIError.decoding(APIError.describe(error))
        }
    }
}

/// Reads Engelsystem's `/atom` news feed. The feed does not tell whether a post is pinned or highlighted;
/// whether it is a meeting is known from the request (`meetings=0` / `meetings=1`).
final class NewsFeedParser: NSObject, XMLParserDelegate {
    private let areMeetings: Bool
    private let dateFormatter = ISO8601DateFormatter()
    private var news: [News] = []
    private var isInEntry = false
    private var link = ""
    private var fields: [String: String] = [:]
    private var text = ""

    private init(areMeetings: Bool) {
        self.areMeetings = areMeetings
    }

    static func news(from data: Data, areMeetings: Bool) throws -> [News] {
        let delegate = NewsFeedParser(areMeetings: areMeetings)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else { throw APIError.decoding("invalid news feed") }
        return delegate.news
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        text = ""
        if elementName == "entry" {
            isInEntry = true
            link = ""
            fields = [:]
        } else if elementName == "link", isInEntry {
            link = attributes["href"] ?? ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard isInEntry else { return }
        if elementName == "entry" {
            isInEntry = false
            appendEntry()
        } else {
            fields[elementName] = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// The post's id is only part of its link (`…/news/12`). It is the same id the API uses, so a post
    /// is not duplicated when the account gets access to the API later.
    private func appendEntry() {
        guard let id = URL(string: link).flatMap({ Int($0.lastPathComponent) }),
              let createdAt = dateFormatter.date(from: fields["published"] ?? "") else { return }
        news.append(News(
            id: id, name: title, text: fields["content"] ?? "", isMeeting: areMeetings, isPinned: false,
            isHighlighted: false, createdAt: createdAt,
            updatedAt: dateFormatter.date(from: fields["updated"] ?? ""), url: link))
    }

    /// The feed puts a translated marker such as "[Meeting]" in front of a meeting's title.
    private var title: String {
        let title = fields["title"] ?? ""
        guard areMeetings else { return title }
        return title.replacingOccurrences(of: #"^\[[^\]]*\]\s*"#, with: "", options: .regularExpression)
    }
}
