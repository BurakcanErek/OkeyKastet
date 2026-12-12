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
        let days = (0..<7).reversed().map { calendar.date(byAdding: .day, value: -$0, to: today)! }

        let online = await LiveStats.shared.connections
        let waiting = await services.matchmaker.waitingCount
        let tables = await services.rooms.count

        let totalPlayers = try await Player.query(on: db).count()
        let newToday = try await Player.query(on: db).filter(\.$createdAt >= today).count()
        let activeToday = try await Player.query(on: db).filter(\.$lastSeen >= today).count()
        let appleAccounts = try await Player.query(on: db).filter(\.$appleSubject != nil).count()

        let quickToday = try await MatchLog.query(on: db).filter(\.$createdAt >= today).filter(\.$kind == "quick").count()
        let privateToday = try await MatchLog.query(on: db).filter(\.$createdAt >= today).filter(\.$kind == "private").count()
        let realQuickToday = try await MatchLog.query(on: db).filter(\.$createdAt >= today)
            .filter(\.$kind == "quick").filter(\.$humans >= 2).count()

        let salesToday = try await ChipPurchase.query(on: db).filter(\.$environment == "Production")
            .filter(\.$createdAt >= today).count()
        let salesTotal = try await ChipPurchase.query(on: db).filter(\.$environment == "Production").count()

        var newPerDay: [Int] = [], matchesPerDay: [Int] = []
        for (i, day) in days.enumerated() {
            let end = i + 1 < days.count ? days[i + 1] : calendar.date(byAdding: .day, value: 1, to: today)!
            newPerDay.append(try await Player.query(on: db).filter(\.$createdAt >= day).filter(\.$createdAt < end).count())
            matchesPerDay.append(try await MatchLog.query(on: db).filter(\.$createdAt >= day).filter(\.$createdAt < end).count())
        }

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
            let cols = zip(days, values).map { day, value in
                "<div class=b><span>\(value)</span><i style=\"height:\(max(Double(value) / Double(top) * 100, 2))%\"></i>"
                    + "<em>\(dayName.string(from: day))</em></div>"
            }.joined()
            return "<h2>\(title)</h2><div class=bars>\(cols)</div>"
        }
        let reportRows = reports.isEmpty ? "<p class=n>Son 7 günde şikayet yok.</p>" : "<table>" + reports.map { r in
            let text = r.messageText.map { "“\(Self.escape($0))”" } ?? "—"
            return "<tr><td>\(r.createdAt.map { time.string(from: $0) } ?? "")</td>"
                + "<td><b>\(Self.escape(names[r.reported] ?? "?"))</b><br><small>bildiren: \(Self.escape(names[r.reporter] ?? "?"))</small></td>"
                + "<td>\(Self.escape(r.reason))<br><small>\(text)</small></td></tr>"
        }.joined() + "</table>"

        let body = """
        <h1>Okey Kastet <small>\(time.string(from: .now))</small></h1>
        <h2>Şu an</h2>
        <div class=g>
        \(card("Uygulaması açık", "\(online)"))
        \(card("Hızlı maç sırasında", "\(waiting)"))
        \(card("Açık masa", "\(tables)"))
        </div>
        <h2>Bugün</h2>
        <div class=g>
        \(card("Oynayan oyuncu", "\(activeToday)"))
        \(card("Yeni hesap", "+\(newToday)"))
        \(card("Hızlı maç", "\(quickToday)", "\(realQuickToday) tanesinde 2+ gerçek oyuncu"))
        \(card("Arkadaş masası", "\(privateToday)"))
        \(card("Çip satışı", "\(salesToday)", "toplam \(salesTotal)"))
        </div>
        <h2>Toplam</h2>
        <div class=g>
        \(card("Hesap", "\(totalPlayers)", "\(appleAccounts) Apple, \(totalPlayers - appleAccounts) misafir"))
        </div>
        \(bars("Son 7 gün: yeni hesap", newPerDay))
        \(bars("Son 7 gün: başlayan maç", matchesPerDay))
        <h2>Şikayetler (son 7 gün)</h2>
        \(reportRows)
        <p class=n>Maç sayıları bu sayfanın eklendiği günden itibaren tutuluyor. “Oynayan” uygulamayı bugün açanları sayar.</p>
        """
        var headers = HTTPHeaders()
        headers.contentType = .html
        headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return Response(status: .ok, headers: headers, body: .init(string: Self.page(body)))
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
        td{padding:8px 10px;border-bottom:1px solid #34405A;vertical-align:top;font-size:13px}small{color:#A3AEC4}
        </style></head><body>\(body)</body></html>
        """
    }
}
