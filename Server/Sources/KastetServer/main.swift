import Fluent
import FluentPostgresDriver
import FluentSQLiteDriver
import JWT
import Vapor

// Giriş noktası. Railway gibi barındırmalar dinlenecek portu `PORT`, veritabanını `DATABASE_URL`
// (PostgreSQL) ortam değişkeniyle verir. Yerelde hesaplar `kastet.sqlite` dosyasında tutulur.
var env = try Environment.detect()
try LoggingSystem.bootstrap(from: &env)
let app = try await Application.make(env)
app.http.server.configuration.hostname = "0.0.0.0"
if let port = Environment.get("PORT").flatMap(Int.init) {
    app.http.server.configuration.port = port
}

if let url = Environment.get("DATABASE_URL") {
    try app.databases.use(.postgres(url: url), as: .psql)
} else {
    app.databases.use(.sqlite(.file(Environment.get("SQLITE_PATH") ?? "kastet.sqlite")), as: .sqlite)
}
app.migrations.add(CreatePlayers())
app.migrations.add(AddShopItems())
app.migrations.add(CreateChipPurchases())
app.migrations.add(CreateAdTickets())
app.migrations.add(AddFriends())
app.migrations.add(CreateMessaging())
app.migrations.add(AddLastSpin())
app.migrations.add(AssignNumberNames())
app.migrations.add(CreateMatchLog())
try await app.autoMigrate().get()
app.jwt.apple.applicationIdentifier = AccountRoutes.bundleID
await AppleAccount.configure(app)

let ledger = Ledger(database: { app.db })
let rooms = Rooms(ledger: ledger)
let services = Services(rooms: rooms, invites: InviteBox(), matchmaker: Matchmaker(rooms: rooms), database: { app.db })

app.get("health") { _ in "ok" }
try app.register(collection: AccountRoutes())
try app.register(collection: LegalRoutes())
try app.register(collection: FriendRoutes(invites: services.invites, rooms: rooms, matchmaker: services.matchmaker))
try app.register(collection: MessageRoutes(limiter: MessageLimiter()))
try app.register(collection: ChipRoutes(sales: ChipSales(logger: app.logger)))
try app.register(collection: AdRewardRoutes())
try app.register(collection: AdminRoutes(services: services))
app.webSocket("ws") { _, socket in
    Client(socket: socket, services: services).attach()
}

try await app.execute()
try await app.asyncShutdown()
