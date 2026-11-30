import SwiftUI

@main
struct Okey101App: App {
    /// Mağazadan seçilen taş görünüşü; bütün taşlara ortamdan iner.
    @AppStorage(TileSkin.storageKey) private var tileStyle = 0

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.tileSkin, TileSkin.skin(tileStyle))
        }
    }
}
