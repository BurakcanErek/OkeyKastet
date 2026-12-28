/// Sunucuda ve oyuncunun kendi koltuğuna göre döndürülmüş görünümde
/// karşılıklı koltuklar daima bir takımdır. Bireysel puanlar korunur.
public enum KastetTeams {
    public static func partner(of seat: Int) -> Int {
        (seat + 2) % Deal.playerCount
    }

    /// Oyuncunun bakışından ilk değer kendi takımı, ikincisi rakip takımdır.
    public static func totals(_ scores: [Int]) -> [Int] {
        precondition(scores.count == Deal.playerCount)
        return [scores[0] + scores[2], scores[1] + scores[3]]
    }

    public static func leaders(_ scores: [Int]) -> [Int] {
        let teams = totals(scores)
        if teams[0] == teams[1] { return [0, 1, 2, 3] }
        return teams[0] < teams[1] ? [0, 2] : [1, 3]
    }
}
