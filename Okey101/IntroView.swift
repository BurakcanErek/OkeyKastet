import SwiftUI

/// Açılış ekranı: amblem bulanıktan netleşerek büyür, üstünden bir parıltı geçer,
/// alt yazı belirir ve giriş ekranına geçilir. Dokununca atlanır.
struct IntroView: View {
    let onFinish: () -> Void

    @State private var appeared = false
    @State private var shine: CGFloat = 0
    @State private var showsTagline = false
    @State private var finished = false

    var body: some View {
        FeltTable {
            VStack(spacing: 14) {
                Emblem(height: 260)
                    .overlay(ShineSweep(progress: shine).mask(Emblem(height: 260)))
                    .scaleEffect(appeared ? 1 : 0.78)
                    .blur(radius: appeared ? 0 : 18)
                    .opacity(appeared ? 1 : 0)
                Text("Taş atmak yok; masa herkesin.")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.muted)
                    .opacity(showsTagline ? 1 : 0)
                    .offset(y: showsTagline ? 0 : 8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .task { await play() }
    }

    private func play() async {
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.spring(response: 0.7, dampingFraction: 0.72)) { appeared = true }
        SoundEngine.shared.play(.lay)
        Haptics.thud()
        try? await Task.sleep(for: .milliseconds(550))
        guard !finished else { return }
        withAnimation(.easeInOut(duration: 0.8)) { shine = 1 }
        try? await Task.sleep(for: .milliseconds(350))
        withAnimation(.easeOut(duration: 0.45)) { showsTagline = true }
        try? await Task.sleep(for: .milliseconds(1200))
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
