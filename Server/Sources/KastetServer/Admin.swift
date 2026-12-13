import Fluent
import Foundation
import Vapor

// MARK: - Maç kaydı

/// Başlayan her maçın kısa kaydı (yalnızca istatistik için): tür ve masadaki gerçek oyuncu sayısı.
final class MatchLog: Model, @unchecked Sendable {
    static let schema = "match_log"

    @ID(key: .id) var id: UUID?
    /// "quick" (hızlı maç) ya da "private" (arkadaş masası).
    @Field(key: "kind") var kind: String
    @Field(key: "humans") var humans: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(kind: String, humans: Int) {
        self.kind = kind
        self.humans = humans
    }
}

struct CreateMatchLog: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(MatchLog.schema)
            .id()
            .field("kind", .string, .required)
            .field("humans", .int, .required)
            .field("created_at", .datetime)
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(MatchLog.schema).delete()
    }
}

// MARK: - Anlık sayaç

/// Açık WebSocket bağlantıları (uygulaması açık oyuncular).
actor LiveStats {
    static let shared = LiveStats()
    private(set) var connections = 0

    func opened() { connections += 1 }
    func closed() { connections = max(0, connections - 1) }
}

// MARK: - Yönetici sayfası

/// `/yonetim`: yalnızca okuyan istatistik sayfası. `ADMIN_PASSWORD` tanımlı değilse sayfa yoktur (404).
/// Tarayıcı kullanıcı adı ve şifre sorar (HTTP Basic); kullanıcı adı önemsizdir.
struct AdminRoutes: RouteCollection {
    let services: Services

    func boot(routes: RoutesBuilder) throws {
        routes.get("yonetim", use: page)
    }

    private static let zone = TimeZone(identifier: "Europe/Istanbul")!

    private func authorized(_ req: Request) throws -> Bool {
        guard let password = Environment.get("ADMIN_PASSWORD"), !password.isEmpty else {
            throw Abort(.notFound)
        }
        guard let given = req.headers.basicAuthorization?.password else { return false }
        let a = Array(SHA256.hash(data: Data(given.utf8))), b = Array(SHA256.hash(data: Data(password.utf8)))
        return zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    func page(req: Request) async throws -> Response {
        guard try authorized(req) else {
            var headers = HTTPHeaders()
            headers.replaceOrAdd(name: .wwwAuthenticate, value: "Basic realm=\"Okey Kastet\", charset=\"UTF-8\"")
            return Response(status: .unauthorized, headers: headers)
        }
        let db = req.db
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.zone
        let today = calendar.startOfDay(for: .now)
        let span = [7, 14, 30].contains(req.query[Int.self, at: "gun"] ?? 0) ? req.query[Int.self, at: "gun"]! : 7
        let days = (0..<span).reversed().map { calendar.date(byAdding: .day, value: -$0, to: today)! }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!

        let online = await LiveStats.shared.connections
        let waiting = await services.matchmaker.waitingCount
        let tables = await services.rooms.count

        let totalPlayers = try await Player.query(on: db).count()
        let appleAccounts = try await Player.query(on: db).filter(\.$appleSubject != nil).count()
        let salesTotal = try await ChipPurchase.query(on: db).filter(\.$environment == "Production").count()

        // Dönem özetleri: bugün, son 7 gün, son 30 gün (bugün dahil).
        struct Period { let title: String; let start: Date }
        let periods = [
            Period(title: "Bugün", start: today),
            Period(title: "Son 7 gün", start: calendar.date(byAdding: .day, value: -6, to: today)!),
            Period(title: "Son 30 gün", start: calendar.date(byAdding: .day, value: -29, to: today)!),
        ]
        let monthStart = periods[2].start
        // Son 30 günün kayıtları bir kez okunur, dönemlere ve günlere bellekte bölünür.
        let newDates = try await Player.query(on: db).filter(\.$createdAt >= monthStart).all(\.$createdAt).compactMap { $0 }
        let matches = try await MatchLog.query(on: db).filter(\.$createdAt >= monthStart).all()
        let sales = try await ChipPurchase.query(on: db).filter(\.$environment == "Production")
            .filter(\.$createdAt >= monthStart).all()

        var rows: [(String, [String])] = [
            ("Oynayan oyuncu", []), ("Yeni hesap", []), ("Hızlı maç", []), ("…2+ gerçek oyunculu", []),
            ("Arkadaş masası", []), ("Çip satışı", []), ("Satılan çip", []),
        ]
        for period in periods {
            let since = { (date: Date?) in (date ?? .distantPast) >= period.start }
            let periodMatches = matches.filter { since($0.createdAt) }
            let periodSales = sales.filter { since($0.createdAt) }
            let values = [
                try await Player.query(on: db).filter(\.$lastSeen >= period.start).count(),
                newDates.filter { $0 >= period.start }.count,
                periodMatches.filter { $0.kind == "quick" }.count,
                periodMatches.filter { $0.kind == "quick" && $0.humans >= 2 }.count,
                periodMatches.filter { $0.kind == "private" }.count,
                periodSales.count,
                periodSales.reduce(0) { $0 + $1.chips },
            ]
            for i in rows.indices { rows[i].1.append(Self.number(values[i])) }
        }

        func perDay<T>(_ items: [T], _ date: (T) -> Date?) -> [Int] {
            days.enumerated().map { i, day in
                let end = i + 1 < days.count ? days[i + 1] : tomorrow
                return items.filter { date($0).map { $0 >= day && $0 < end } ?? false }.count
            }
        }
        let newPerDay = perDay(newDates) { $0 }
        let matchesPerDay = perDay(matches) { $0.createdAt }
        let salesPerDay = perDay(sales) { $0.createdAt }

        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today)!
        let reports = try await PlayerReport.query(on: db).filter(\.$createdAt >= weekAgo)
            .sort(\.$createdAt, .descending).limit(15).all()
        let names = try await Player.query(on: db).filter(\.$id ~~ reports.flatMap { [$0.reported, $0.reporter] }).all()
            .reduce(into: [UUID: String]()) { if let id = $1.id { $0[id] = $1.name } }

        let time = DateFormatter()
        time.timeZone = Self.zone
        time.locale = Locale(identifier: "tr_TR")
        time.dateFormat = "d MMM HH:mm"
        let dayName = DateFormatter()
        dayName.timeZone = Self.zone
        dayName.locale = Locale(identifier: "tr_TR")
        dayName.dateFormat = "EEE d"

        func card(_ label: String, _ value: String, _ note: String = "") -> String {
            "<div class=c><div class=l>\(label)</div><div class=v>\(value)</div>\(note.isEmpty ? "" : "<div class=n>\(note)</div>")</div>"
        }
        func bars(_ title: String, _ values: [Int]) -> String {
            let top = max(values.max() ?? 0, 1)
            let step = days.count > 14 ? 5 : days.count > 7 ? 2 : 1
            let cols = zip(days, values).enumerated().map { i, pair in
                let (day, value) = pair
                let label = (days.count - 1 - i) % step == 0 ? dayName.string(from: day) : ""
                return "<div class=b title=\"\(dayName.string(from: day)): \(value)\"><span>\(days.count > 14 && value == 0 ? "" : "\(value)")</span>"
                    + "<i style=\"height:\(max(Double(value) / Double(top) * 100, 2))%\"></i><em>\(label)</em></div>"
            }.joined()
            return "<h2>\(title)</h2><div class=bars>\(cols)</div>"
        }
        let reportRows = reports.isEmpty ? "<p class=n>Son 7 günde şikayet yok.</p>" : "<table>" + reports.map { r in
            let text = r.messageText.map { "“\(Self.escape($0))”" } ?? "—"
            return "<tr><td>\(r.createdAt.map { time.string(from: $0) } ?? "")</td>"
                + "<td><b>\(Self.escape(names[r.reported] ?? "?"))</b><br><small>bildiren: \(Self.escape(names[r.reporter] ?? "?"))</small></td>"
                + "<td>\(Self.escape(r.reason))<br><small>\(text)</small></td></tr>"
        }.joined() + "</table>"

        let periodTable = "<table class=p><tr><th></th>" + periods.map { "<th>\($0.title)</th>" }.joined() + "</tr>"
            + rows.map { label, cells in "<tr><td>\(label)</td>" + cells.map { "<td>\($0)</td>" }.joined() + "</tr>" }.joined()
            + "</table>"

        let body = """
        <h1>Okey Kastet <small>\(time.string(from: .now))</small></h1>
        <h2>Şu an</h2>
        <div class=g>
        \(card("Uygulaması açık", "\(online)"))
        \(card("Hızlı maç sırasında", "\(waiting)"))
        \(card("Açık masa", "\(tables)"))
        </div>
        <h2>Dönemler</h2>
        \(periodTable)
        <h2>Toplam</h2>
        <div class=g>
        \(card("Hesap", Self.number(totalPlayers), "\(appleAccounts) Apple, \(totalPlayers - appleAccounts) misafir"))
        \(card("Çip satışı", Self.number(salesTotal)))
        </div>
        <div class=tabs>Grafik: \([7, 14, 30].map { $0 == span ? "<b>\($0) gün</b>" : "<a href=\"?gun=\($0)\">\($0) gün</a>" }.joined(separator: " · "))</div>
        \(bars("Son \(span) gün: yeni hesap", newPerDay))
        \(bars("Son \(span) gün: başlayan maç", matchesPerDay))
        \(bars("Son \(span) gün: çip satışı", salesPerDay))
        <h2>Şikayetler (son 7 gün)</h2>
        \(reportRows)
        <p class=n>Maç sayıları bu sayfanın eklendiği günden itibaren tutuluyor. “Oynayan” o dönemde uygulamayı en az bir kez açanları sayar. Satışlar yalnızca gerçek (Production) alımlardır.</p>
        """
        var headers = HTTPHeaders()
        headers.contentType = .html
        headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return Response(status: .ok, headers: headers, body: .init(string: Self.page(body)))
    }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "tr_TR")))
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func page(_ body: String) -> String {
        """
        <!doctype html><html lang="tr"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex">
        <title>Okey Kastet yönetim</title>
        <style>
        body{margin:0;padding:20px;font:15px -apple-system,system-ui,sans-serif;background:#0B0F17;color:#F2F4F8}
        h1{font-size:22px;margin:0 0 8px}h1 small{font-size:13px;color:#A3AEC4;font-weight:400}
        h2{font-size:14px;color:#FF9A3D;margin:22px 0 8px;font-weight:600}
        .g{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px}
        .c{background:#131A26;border:1px solid #34405A;border-radius:12px;padding:12px}
        .l{font-size:12px;color:#A3AEC4}.v{font-size:26px;font-weight:700;margin-top:2px}.n{font-size:12px;color:#A3AEC4}
        .bars{display:flex;gap:6px;height:130px;align-items:flex-end;background:#131A26;border:1px solid #34405A;border-radius:12px;padding:12px}
        .b{flex:1;display:flex;flex-direction:column;align-items:center;height:100%;justify-content:flex-end;font-size:11px;color:#A3AEC4}
        .b i{display:block;width:100%;background:#FF9A3D;border-radius:4px 4px 0 0;margin:3px 0}.b em{font-style:normal}
        table{width:100%;border-collapse:collapse;background:#131A26;border-radius:12px;overflow:hidden}
        .p td,.p th{text-align:right;font-variant-numeric:tabular-nums}.p td:first-child{text-align:left;color:#A3AEC4}
        th{padding:8px 10px;font-size:12px;color:#A3AEC4;font-weight:600;border-bottom:1px solid #34405A}
        .tabs{margin:22px 0 -10px;font-size:13px;color:#A3AEC4}.tabs a{color:#FF9A3D}.tabs b{color:#F2F4F8}
        td{padding:8px 10px;border-bottom:1px solid #34405A;vertical-align:top;font-size:13px}small{color:#A3AEC4}
        </style></head><body>\(body)</body></html>
        """
    }
}
