import SwiftUI

/// Açılış ekranı: logo taşları teker teker masaya iner (önce ortak K, sonra KASTET, sonra OKEY),
/// ardından alt yazı belirir ve giriş ekranına geçilir. Dokununca atlanır.
struct IntroView: View {
    let onFinish: () -> Void

    @State private var revealed = 0
    @State private var showsTagline = false
    @State private var finished = false

    var body: some View {
        FeltTable {
            VStack(spacing: 18) {
                LogoCrossword(size: 1.35, revealed: revealed)
                Text("Taş atmak yok; masa herkesin.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .opacity(showsTagline ? 1 : 0)
                    .offset(y: showsTagline ? 0 : 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .task { await play() }
    }

    private func play() async {
        try? await Task.sleep(for: .milliseconds(350))
        for index in 0..<LogoCrossword.tileCount {
            guard !Task.isCancelled, !finished else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.62)) { revealed = index + 1 }
            SoundEngine.shared.play(.place)
            if index == 0 { Haptics.tap() }
            try? await Task.sleep(for: .milliseconds(index == 0 ? 260 : 110))
        }
        withAnimation(.easeOut(duration: 0.4)) { showsTagline = true }
        try? await Task.sleep(for: .milliseconds(1100))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }
}

#Preview(traits: .landscapeLeft) {
    IntroView {}
}
