import Foundation
import SwiftData
import Testing
@testable import EngelsystemClientKit

/// Bodies in the shape of upstream's `FeedController::shifts` and `api/atom.twig`.
private enum ExportBodies {
    static func shifts(title: String = "Badge check", talkURL: String = "", comment: String = "", mapURL: String = "") -> Data {
        Data("""
        [{"id":900,"shift_id":12,"angel_type_id":3,"user_comment":"","freeloaded_by":null,"shift":{"id":12},
        "name":"Entrance","title":"\(title)","description":"Bring *water*",
        "link":"https://stub.test/shifts?action=view&shift_id=12","Comment":"\(comment)","SID":12,"shifttype_id":4,
        "shifttype_name":"Entrance","shifttype_description":"Check the badges","URL":"\(talkURL)","RID":7,"Name":"Hall 1",
        "map_url":"\(mapURL)","start":1798790400,"start_date":"2027-01-01T09:00:00+01:00","end":1798797600,
        "end_date":"2027-01-01T11:00:00+01:00","timezone":"+01:00","event_timezone":"Europe/Berlin"}]
        """.utf8)
    }

    static func entry(id: String, title: String, published: String = "2026-12-27T10:00:00+01:00") -> String {
        """
        <entry>
            <title>\(title)</title>
            <id>urn:uuid:0</id>
            <link href="https://stub.test/news/\(id)"/>
            <updated>2026-12-27T11:00:00+01:00</updated>
            <published>\(published)</published>
            <author><name>Heaven</name></author>
            <content type="html">
                Fish &amp; chips[more]&lt;b&gt;later&lt;/b&gt;
            </content>
        </entry>
        """
    }

    static func feed(_ entries: String...) -> Data {
        Data("""
        <?xml version="1.0" encoding="utf-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
            <id>https://stub.test/</id><title>Engelsystem</title>
            <link rel="self" type="application/atom+xml" href="https://stub.test/atom"/>
            \(entries.joined())
        </feed>
        """.utf8)
    }
}

extension StubbedNetworkTests {
    /// ADR 0016: an account without the `api` privilege gets shifts and news from the older exports.
    @Suite
    @MainActor
    struct ExportFeedTests {
        private let client = APIClient()
        private let credential = EventCredential(baseURL: "https://stub.test/api/v0-beta", apiKey: "secret-key")
        private let shiftsKey = "GET /api/v0-beta/users/self/shifts"
        private let newsKey = "GET /api/v0-beta/news"

        init() { StubbedNetwork.install() }

        private func routeFeeds() {
            StubURLProtocol.route("GET /atom?meetings=0", body: ExportBodies.feed(ExportBodies.entry(id: "5", title: "[Update] Food")))
            StubURLProtocol.route("GET /atom?meetings=1", body: ExportBodies.feed(ExportBodies.entry(id: "6", title: "[Treffen] Angel meeting")))
        }

        @Test func shiftsComeFromTheExportWhenTheAPIIsForbidden() async throws {
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts(talkURL: "https://talk.test/1"))
            let fetched = try await client.fetchShiftsOrExport(credential)
            #expect(fetched.isLimited)
            #expect(fetched.featureState == .limited)
            let shift = try #require(fetched.items.first)
            #expect(shift.id == 12)
            #expect(shift.name == "Badge check")
            #expect(shift.description == "Bring *water*")
            #expect(shift.location == Reference(id: 7, name: "Hall 1"))
            #expect(shift.shiftType.id == 4)
            #expect(shift.shiftType.name == "Entrance")
            #expect(shift.shiftType.description == "Check the badges")
            #expect(shift.startsAt == Date(timeIntervalSince1970: 1_798_790_400))
            #expect(shift.endsAt.timeIntervalSince(shift.startsAt) == 7200)
            #expect(shift.talkUrl == "https://talk.test/1")
            #expect(shift.url == "https://stub.test/shifts?action=view&shift_id=12")
            #expect(shift.neededAngelTypes.isEmpty)
        }

        @Test func theExportGetsTheKeyAsAHeaderNeverInTheAddress() async throws {
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts())
            let fetched = try await client.fetchShiftsOrExport(credential)
            #expect(fetched.items.first?.talkUrl == nil)
            let request = try #require(StubURLProtocol.recorded.last)
            #expect(request.url?.absoluteString == "https://stub.test/shifts-json-export")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "secret-key")
        }

        @Test func aWorkingAPIIsNeverReplacedByAnExport() async throws {
            try StubURLProtocol.route(shiftsKey, data: DemoData.shifts)
            try StubURLProtocol.route(newsKey, data: DemoData.news)
            let shifts = try await client.fetchShiftsOrExport(credential)
            let news = try await client.fetchNewsOrFeed(credential)
            #expect(shifts.featureState == .available)
            #expect(news.featureState == .available)
            #expect(StubURLProtocol.recorded.count == 2)
        }

        @Test func anExportThatIsRefusedMissingOrAWebPageLeavesTheOriginalAnswer() async {
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", status: 403)
            await #expect(throws: APIError.forbidden) { _ = try await client.fetchShiftsOrExport(credential) }
            StubURLProtocol.route("GET /shifts-json-export", status: 404)
            await #expect(throws: APIError.forbidden) { _ = try await client.fetchShiftsOrExport(credential) }
            StubURLProtocol.route("GET /shifts-json-export", body: Data("<html>".utf8), contentType: "text/html; charset=utf-8")
            await #expect(throws: APIError.forbidden) { _ = try await client.fetchShiftsOrExport(credential) }
        }

        @Test func realFailuresStayVisible() async {
            StubURLProtocol.route(shiftsKey, status: 500)
            await #expect(throws: APIError.server(statusCode: 500)) { _ = try await client.fetchShiftsOrExport(credential) }
            #expect(StubURLProtocol.recorded.count == 1)
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", status: 500)
            await #expect(throws: APIError.server(statusCode: 500)) { _ = try await client.fetchShiftsOrExport(credential) }
            StubURLProtocol.route("GET /shifts-json-export", body: Data(#"[{"SID":1}]"#.utf8))
            await #expect(throws: APIError.decoding("missing field “title” at [0]")) {
                _ = try await client.fetchShiftsOrExport(credential)
            }
        }

        @Test func newsAndMeetingsComeFromTheFeed() async throws {
            StubURLProtocol.route(newsKey, status: 403)
            routeFeeds()
            let fetched = try await client.fetchNewsOrFeed(credential)
            #expect(fetched.isLimited)
            #expect(fetched.items.map(\.id) == [5, 6])
            // Only a meeting's marker is removed; brackets in other titles belong to the title.
            #expect(fetched.items.map(\.name) == ["[Update] Food", "Angel meeting"])
            #expect(fetched.items.map(\.isMeeting) == [false, true])
            let post = fetched.items[0]
            #expect(post.text == "Fish & chips[more]<b>later</b>")
            #expect(post.url == "https://stub.test/news/5")
            #expect(post.updatedAt?.timeIntervalSince(post.createdAt) == 3600)
            #expect(post.commentsCount == nil)
        }

        @Test func feedEntriesWithoutAnIDOrDateAreSkippedAndABrokenFeedIsAnError() throws {
            let feed = ExportBodies.feed(
                ExportBodies.entry(id: "none", title: "A"), ExportBodies.entry(id: "8", title: "B", published: ""),
                "<entry><link/></entry><entry/>", ExportBodies.entry(id: "9", title: "C"))
            #expect(try NewsFeedParser.news(from: feed, areMeetings: false).map(\.id) == [9])
            #expect(throws: APIError.decoding("invalid news feed")) {
                try NewsFeedParser.news(from: Data("<feed><entry>".utf8), areMeetings: false)
            }
        }

        @Test func aFeedEntryWithOnlyALinkAndADateIsStillRead() throws {
            let link = #"<link href="https://stub.test/news/3"/>"#
            let feed = ExportBodies.feed(
                "<entry>\(link)</entry>", "<entry>\(link)<published>2026-12-27T10:00:00+01:00</published></entry>")
            let news = try NewsFeedParser.news(from: feed, areMeetings: false)
            #expect(news.map(\.id) == [3])
            #expect(news.map(\.name) == [""])
            #expect(news.map(\.text) == [""])
            #expect(news.first?.updatedAt == nil)
        }

        @Test func syncingCachesExportedDataAndRecordsWhatIsMissing() async throws {
            let schema = Schema([Instance.self, CachedShift.self, CachedNews.self])
            let context = ModelContext(try ModelContainer(
                for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
            let instance = Instance(name: "Stub", baseURL: "https://stub.test", apiKeyKeychainRef: "ref")
            context.insert(instance)
            let capabilities = ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!)
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route(newsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts())
            routeFeeds()

            let shiftService = ShiftSyncService(capabilities: capabilities)
            let first = try await shiftService.sync(instance: instance, credential: credential, in: context)
            #expect(first.featureState == .limited)
            #expect(first.didChange)
            #expect(first.shifts.map(\.locationName) == ["Hall 1"])
            let second = try await shiftService.sync(instance: instance, credential: credential, in: context)
            #expect(!second.didChange)

            let newsService = NewsSyncService(capabilities: capabilities)
            let news = try await newsService.sync(instance: instance, credential: credential, in: context)
            #expect(news.featureState == .limited)
            #expect(news.insertedItems.count == 2)

            func state(_ feature: ServerFeature) -> FeatureState { capabilities.status(feature, for: instance.id).state }
            #expect(state(.shiftTypeDescription) == .available)
            #expect(state(.shiftTeam) == .notAllowed)
            #expect(state(.signOutDeadline) == .notAllowed)
            #expect(state(.newsComments) == .unknown)

            // The account got the `api` privilege: the same post is updated in place, not duplicated.
            let post = News(id: 5, name: "Food", text: "New", isMeeting: false, isPinned: true, isHighlighted: false,
                            createdAt: Date(), updatedAt: nil, url: "https://stub.test/news/5", commentsCount: 1)
            try StubURLProtocol.route(newsKey, data: [post])
            let full = try await newsService.sync(instance: instance, credential: credential, in: context)
            #expect(full.featureState == .available)
            #expect(full.insertedItems.isEmpty)
            #expect(state(.newsComments) == .available)
        }

        @Test func theOwnCommentIsKeptAndShownUntilTheAPITakesOver() async throws {
            let schema = Schema([Instance.self, CachedShift.self])
            let context = ModelContext(try ModelContainer(
                for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
            let instance = Instance(name: "Stub", baseURL: "https://stub.test", apiKeyKeychainRef: "ref")
            let service = ShiftSyncService(
                capabilities: ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!))
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts(comment: "I am late"))
            let shift = try #require(
                try await service.sync(instance: instance, credential: credential, in: context).shifts.first)
            #expect(ShiftDetail(shift: shift, ownUserID: nil).ownComment == "I am late")

            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts())
            _ = try await service.sync(instance: instance, credential: credential, in: context)
            #expect(ShiftDetail(shift: shift, ownUserID: nil).ownComment == nil)
        }

        @Test func theLocationsOfTheOwnShiftsReplaceARefusedList() async throws {
            let schema = Schema([Instance.self, CachedLocation.self])
            let context = ModelContext(try ModelContainer(
                for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
            let instance = Instance(name: "Stub", baseURL: "https://stub.test", apiKeyKeychainRef: "ref")
            let capabilities = ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!)
            let service = LocationSyncService(capabilities: capabilities)
            let locationsKey = "GET /api/v0-beta/locations"

            StubURLProtocol.route(locationsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts(mapURL: "https://map.test/h1"))
            let first = try await service.sync(instance: instance, credential: credential, in: context)
            #expect(first.map(\.name) == ["Hall 1"])
            #expect(first.first?.mapUrl == "https://map.test/h1")
            #expect(first.first?.url == "https://stub.test/locations?action=view&location_id=7")
            #expect(capabilities.status(.locationsList, for: instance.id).state == .limited)

            // Details the API delivered earlier survive the export, which does not know them.
            try StubURLProtocol.route(locationsKey, data: [Location(
                id: 7, name: "Hall", description: "Left door", contact: ContactDect(dect: "1234"), url: "https://stub.test/l")])
            _ = try await service.sync(instance: instance, credential: credential, in: context)
            StubURLProtocol.route(locationsKey, status: 403)
            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts())
            let again = try await service.sync(instance: instance, credential: credential, in: context)
            #expect(again.first?.name == "Hall 1")
            #expect(again.first?.locationDescription == "Left door")
            #expect(again.first?.contactDect == "1234")
            #expect(again.first?.mapUrl == nil)

            // Without shifts there is nothing to show: the area is hidden as before.
            StubURLProtocol.route("GET /shifts-json-export", body: Data("[]".utf8))
            #expect(try await service.sync(instance: instance, credential: credential, in: context).isEmpty)
            #expect(capabilities.status(.locationsList, for: instance.id).state == .notAllowed)
        }

        @Test func sharedLocationsAreListedOnce() async throws {
            let one = String(decoding: ExportBodies.shifts(), as: UTF8.self).dropFirst().dropLast()
            StubURLProtocol.route("GET /shifts-json-export", body: Data("[\(one),\(one)]".utf8))
            #expect(try await client.fetchShiftLocations(credential).map(\.id) == [7])
        }

        @Test func onlyAnAccountThatReadsNeitherShiftsNorNewsIsLockedOut() {
            let capabilities = ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!)
            let id = UUID()
            #expect(!capabilities.isLockedOut(id))
            capabilities.record(.shifts, afterFailure: .forbidden, for: id)
            #expect(!capabilities.isLockedOut(id))
            capabilities.record(.news, afterFailure: .forbidden, for: id)
            #expect(capabilities.isLockedOut(id))
            capabilities.record(.news, state: .limited, evidence: .probe, for: id)
            #expect(!capabilities.isLockedOut(id))
            #expect(ServerCapabilities.lockedOutText(instanceName: "40C3").hasPrefix("40C3: the server refuses shifts and news"))
        }

        @Test func theConnectionSummaryTellsThatTheFallbackIsUsed() async throws {
            let api = "GET /api/v0-beta/users/self"
            StubURLProtocol.route(api, status: 403)
            StubURLProtocol.route(shiftsKey, status: 403)
            StubURLProtocol.route(newsKey, status: 403)
            // Neither the API nor an export: most likely a wrong key, which this server also answers with 403.
            #expect(await client.connectionSummary(credential)?.contains("check the API key") == true)
            // A broken server is not a refusal.
            StubURLProtocol.route(newsKey, status: 500)
            #expect(await client.connectionSummary(credential) == nil)
            StubURLProtocol.route(newsKey, status: 403)

            StubURLProtocol.route("GET /shifts-json-export", body: ExportBodies.shifts())
            #expect(await client.connectionSummary(credential)?.contains("Shifts from the server's export") == true)
            routeFeeds()
            #expect(await client.connectionSummary(credential)
                == "No API access for this account. Fallback in use: Shifts and news from the server's export, with less detail.")
            try StubURLProtocol.route(shiftsKey, data: DemoData.shifts)
            #expect(await client.connectionSummary(credential)?.contains("News from the server's export") == true)
            // The server tells the privileges: the features summary as before.
            let demo = EventCredential(baseURL: Instance.demoBaseURL + "/api/v0-beta", apiKey: "demo")
            #expect(await client.connectionSummary(demo) == ServerCapabilities.featureSummary(privileges: ["api"]))
        }

        @Test func theTestsFindingsFeedTheFeaturesList() {
            let capabilities = ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!)
            let id = UUID()
            capabilities.recordExportUse(ExportUse(shifts: false, news: false), for: id)
            #expect(capabilities.status(.shifts, for: id).state == .unknown)
            #expect(capabilities.status(.news, for: id).state == .unknown)
            capabilities.recordExportUse(ExportUse(shifts: true, news: true), for: id)
            #expect(capabilities.status(.shifts, for: id).state == .limited)
            #expect(capabilities.status(.news, for: id).state == .limited)
            #expect(capabilities.status(.shiftTeam, for: id).state == .notAllowed)
        }

        @Test func limitedCountsAsUsable() {
            let capabilities = ServerCapabilities(defaults: UserDefaults(suiteName: "Export-\(UUID().uuidString)")!)
            let id = UUID()
            capabilities.record(.shifts, state: .limited, evidence: .probe, for: id)
            #expect(capabilities.isAvailable(.shifts, for: id))
            #expect(capabilities.summary(for: id).available == 1)
            #expect(FeatureListLayout.startsExpanded([.limited]))
            #expect(FeatureListLayout.ordered([.news, .shifts], state: { $0 == .shifts ? .limited : .available }) == [.shifts, .news])
        }
    }
}
