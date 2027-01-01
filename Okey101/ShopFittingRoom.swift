import SwiftUI

/// Yalnızca önizleme ağacında kullanılır. Hesap ve cihazdaki etkin seçimler değişmez.
struct ShopLook {
    var table: Int
    var rack: Int
    var tiles: Int
    var showsControls = true
    private let equipped: (rack: Int, tiles: Int)

    init(item: ShopItem, profile: PlayerProfile) {
        equipped = (profile.equipped(.rack), profile.equipped(.tiles))
        table = item.kind == .table ? item.index : profile.equipped(.table)
        rack = item.atelier?.rack.index ?? (item.kind == .rack ? item.index : equipped.rack)
        tiles = item.atelier?.tiles.index ?? (item.kind == .tiles ? item.index : equipped.tiles)
    }

    private var suggestion: (rack: Int, tiles: Int) {
        switch table {
        case 1: (13, 7)
        case 2: (2, 4)
        case 3: (12, 6)
        case 4: (15, 9)
        case 5: (8, 1)
        case 6: (14, 8)
        default: (4, 2)
        }
    }

    var isMatched: Bool { (rack, tiles) == suggestion }
    var isEquipped: Bool { (rack, tiles) == equipped }

    /// Aynı masada önerilen takımla oyuncunun kullandığı takımı karşılaştır.
    mutating func toggleMatch() {
        (rack, tiles) = isMatched ? equipped : suggestion
    }
}

extension EnvironmentValues {
    @Entry var shopLook: ShopLook? = nil
}

struct ShopFittingRoom: View {
    @State private var look: ShopLook
    @State private var meldCount = 3
    @State private var sample: GameModel?
    private let close: () -> Void

    init(item: ShopItem, profile: PlayerProfile, close: @escaping () -> Void) {
        _look = State(initialValue: ShopLook(item: item, profile: profile))
        self.close = close
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let sample {
                TableView(model: sample, onExit: {})
                    .id(ObjectIdentifier(sample))
                    .environment(\.shopLook, look)
                    .environment(\.tileSkin, TileSkin.skin(look.tiles))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            Button { look.showsControls.toggle() } label: {
                Color.clear.contentShape(Rectangle())
            }
            .accessibilityLabel(look.showsControls ? "Önizleme araçlarını gizle" : "Önizleme araçlarını göster")
            if look.showsControls {
                GeometryReader { geo in
                    toolbar(compact: geo.size.width < 730)
                }
                .frame(height: 48)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.cream)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onChange(of: meldCount, initial: true) {
            sample = ShopSample.model(meldCount: meldCount)
        }
    }

    private func toolbar(compact: Bool) -> some View {
        HStack(spacing: 5) {
            picker(.table, selection: $look.table, label: "Masa", compact: compact)
            picker(.rack, selection: $look.rack, label: "Istaka", compact: compact)
            picker(.tiles, selection: $look.tiles, label: "Taş", compact: compact)
            Button {
                look.toggleMatch()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: look.isMatched ? "person.fill" : "wand.and.stars")
                    Text(look.isMatched ? "Benim" : "Takım").font(.system(size: 10, weight: .semibold))
                }
                .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .foregroundStyle(Theme.brassLight)
            .disabled(look.isMatched && look.isEquipped)
            .accessibilityLabel(look.isMatched ? "Kendi ıstakana ve taşlarına dön" : "Masaya uygun ıstaka ve taşları dene")
            Button {
                meldCount = meldCount == 3 ? 11 : (meldCount == 11 ? 0 : 3)
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text(meldCount == 0 ? "Boş" : "\(meldCount) per")
                        .font(.system(size: 10, weight: .semibold))
                }
                .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Masadaki per sayısını değiştir")
            .accessibilityValue("\(meldCount) per")
            icon("xmark", label: "Önizlemeyi kapat", action: close)
                .background(Circle().fill(.white.opacity(0.12)).padding(4))
        }
        .padding(.horizontal, 6)
        .frame(height: 48)
        .background(Color(hex: 0x181B1F).ignoresSafeArea(edges: [.horizontal, .top]))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.brass.opacity(0.45)).frame(height: 1) }
    }

    private func picker(_ kind: ShopKind, selection: Binding<Int>, label: String, compact: Bool) -> some View {
        let items = Shop.items(kind)
        let current = items.firstIndex { $0.index == selection.wrappedValue } ?? 0
        return HStack(spacing: 0) {
            if !compact {
                icon("chevron.left", label: "Önceki " + label) {
                    selection.wrappedValue = items[(current + items.count - 1) % items.count].index
                }
            }
            Menu {
                Picker(label, selection: selection) {
                    ForEach(items) { item in Text(item.name).tag(item.index) }
                }
            } label: {
                VStack(spacing: 1) {
                    HStack(spacing: 3) {
                        Text(label)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.brassLight)
                    Text(items[current].name).font(Theme.display(14)).lineLimit(1).minimumScaleFactor(0.72)
                }
                .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(label)
            .accessibilityValue(items[current].name)
            if !compact {
                icon("chevron.right", label: "Sonraki " + label) {
                    selection.wrappedValue = items[(current + 1) % items.count].index
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(.black.opacity(0.37)))
    }

    private func icon(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}
