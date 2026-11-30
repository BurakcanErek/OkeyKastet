import SwiftUI

@main
struct Okey101App: App {
    /// Mağazadan seçilen taş görünüşü; bütün taşlara ortamdan iner.
    @AppStorage(TileSkin.storageKey) private var tileStyle = 0
    @AppStorage(TableSkin.storageKey) private var tableStyle = 0

    var body: some Scene {
        WindowGroup {
            ZStack {
                // iPad'de ölçeklenen tuvalin dışında kalan (durum çubuğu) şeritler de keçe olsun.
                Rectangle().fill(TableSkin.skin(tableStyle).felt).ignoresSafeArea()
                ScaledCanvas {
                    RootView()
                }
            }
            .environment(\.tileSkin, TileSkin.skin(tileStyle))
        }
    }
}
