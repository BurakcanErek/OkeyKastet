import Foundation
import Testing
@testable import OkeyEngine

@Suite("Mağaza kataloğu")
struct ShopTests {
    @Test func catalogHasStableIDs() {
        #expect(Set(Shop.items.map(\.id)).count == Shop.items.count)
        #expect(Shop.items(.rack).map(\.index) == Array(0...15))
        #expect(Shop.items(.tiles).map(\.index) == Array(0...9))
        #expect(Shop.items(.table).map(\.index) == Array(0...6))
        #expect(Shop.item(ShopRef(kind: .rack, index: 10))?.unlock == .rating(1_400))
        #expect(Shop.item(ShopRef(kind: .rack, index: 11))?.unlock == .wins(100))
        #expect(Shop.item(ShopRef(kind: .tiles, index: 5))?.name == "Altın kenar")
        #expect(Shop.item(ShopRef(kind: .rack, index: -1)) == nil)
        #expect(Shop.item(ShopRef(kind: .tiles, index: -1)) == nil)
    }

    @Test func tableCatalogKeepsExistingEntitlements() {
        let tables = Shop.items(.table)
        #expect(tables.map(\.id) == (0...6).map { "table.\($0)" })
        #expect(tables.map(\.price) == [0, 2_000, 3_000, 4_000, 6_000, 20_000, 0])
        #expect(tables.compactMap(\.unlock) == [.wins(50)])
        #expect(tables.last?.unlock == .wins(50))
        #expect(tables.map(\.name) == ["Çay Bahçesi", "Boğaz Gecesi", "Nar Çiçeği", "İznik Avlusu",
                                       "Kara Elmas", "Taç", "Zafer"])
        let profile = PlayerProfile(name: "Test", avatar: 0, chips: 0, rating: 900, games: 75, wins: 50,
                                    dailyAvailable: true, isGuest: true, owned: ["table.3", "table.6"], equipped: ["table": 3])
        #expect(tables.filter { profile.owns($0) }.map(\.index) == [0, 3, 6])
        #expect(profile.equipped(.table) == 3)
    }

    @Test func luxuryCatalogAndPrices() {
        let products = Shop.items.filter { $0.atelier != nil }
        #expect(ShopKind.allCases == [.rack, .table, .tiles])
        #expect(products.map(\.id) == ["rack.12", "tiles.6", "rack.13", "tiles.7",
                                        "rack.14", "tiles.8", "rack.15", "tiles.9"])
        #expect(products.map(\.price) == [50_000, 30_000, 65_000, 35_000, 80_000, 45_000, 100_000, 50_000])
        #expect(products.allSatisfy { $0.unlock == nil && !$0.isDefault })
    }

    @Test(arguments: Atelier.allCases)
    func separateOwnershipAndEquipment(_ style: Atelier) throws {
        var profile = PlayerProfile(name: "Test", avatar: 2, chips: 0, rating: 1500, games: 200, wins: 100,
                                    dailyAvailable: true, isGuest: true, owned: ["rack.11", "tiles.5"])
        let rack = style.rack
        let tiles = style.tiles
        for item in [rack, tiles] {
            #expect(item.atelier == style)
            #expect(!profile.owns(item))
            let data = try JSONEncoder().encode(item.ref)
            let ref = try JSONDecoder().decode(ShopRef.self, from: data)
            #expect(Shop.item(ref) == item)
        }
        profile.owned.append(rack.id)
        profile.equipped["rack"] = rack.index
        #expect(profile.owns(rack))
        #expect(!profile.owns(tiles))
        profile.owned.append(tiles.id)
        profile.equipped["tiles"] = tiles.index
        let saved = try JSONEncoder().encode(profile)
        let restored = try JSONDecoder().decode(PlayerProfile.self, from: saved)
        #expect(restored.equipped(.rack) == rack.index)
        #expect(restored.equipped(.tiles) == tiles.index)
        #expect(restored.owns(tiles))
        #expect(restored.owned.contains("rack.11"))
    }
}
