import Vapor

// Giriş noktası. Railway gibi barındırmalar dinlenecek portu `PORT` ortam değişkeniyle verir.
var env = try Environment.detect()
try LoggingSystem.bootstrap(from: &env)
let app = try await Application.make(env)
app.http.server.configuration.hostname = "0.0.0.0"
if let port = Environment.get("PORT").flatMap(Int.init) {
    app.http.server.configuration.port = port
}

let rooms = Rooms()
app.get("health") { _ in "ok" }
app.webSocket("ws") { _, socket in
    let client = Client(socket: socket, rooms: rooms)
    socket.onText { _, text in await client.receive(text) }
    socket.onClose.whenComplete { _ in Task { await client.disconnected() } }
}

try await app.execute()
try await app.asyncShutdown()
