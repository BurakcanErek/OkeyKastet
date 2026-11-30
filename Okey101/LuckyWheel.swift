import SwiftUI

/// Günlük şans çarkı. Sonucu sunucu seçer; çark o dilimde duracak şekilde döner.
struct LuckyWheelPanel: View {
    let account: Account
    let onClose: () -> Void

    @State private var rotation: Double = 0
    @State private var spinning = false
    @State private var won: SpinResult?
    @State private var revealSerial = 0

    private static let slices = LuckyWheel.slices
    private static var sliceAngle: Double { 360 / Double(slices.count) }

    var body: some View {
        let ready = account.profile?.spinAvailable == true
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { if !spinning { onClose() } }
            HStack(spacing: 28) {
                wheel
                    .frame(width: 250, height: 250)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Şans çarkı").font(Theme.display(24)).foregroundStyle(Theme.brass)
                    if let won {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kazandın!").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.muted)
                            HStack(spacing: 6) {
                                ChipIcon(size: 26)
                                Text("+\(won.chips.formatted())")
                                    .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Theme.brassLight)
                            }
                        }
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                    } else {
                        Text(ready ? "Günde bir kez ücretsiz çevir; 1000 çipe kadar kazan."
                                   : "Bugünkü hakkını kullandın. Çark gece yarısı yenilenir.")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.cream)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if ready && won == nil {
                        Button(action: spin) {
                            Label(spinning ? "Dönüyor…" : "Çevir", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(KahvehaneButtonStyle(kind: .brass, height: 46))
                        .disabled(spinning)
                    } else {
                        Button(won == nil ? "Kapat" : "Harika", action: onClose)
                            .buttonStyle(KahvehaneButtonStyle(kind: won == nil ? .wood : .brass, height: 44))
                    }
                    if let error = account.error, !spinning {
                        Text(error).font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0xF08A7E))
                    }
                }
                .frame(width: 230, alignment: .leading)
            }
            .padding(22)
            .woodPanel(cornerRadius: 22)
        }
        .animation(.spring(duration: 0.4, bounce: 0.35), value: won)
        .sensoryFeedback(.success, trigger: revealSerial)
    }

    // MARK: - Çark

    private var wheel: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2
                for index in Self.slices.indices {
                    // 0. dilimin ortası tepede (−90°).
                    let start = Angle.degrees(-90 - Self.sliceAngle / 2 + Double(index) * Self.sliceAngle)
                    let end = Angle.degrees(start.degrees + Self.sliceAngle)
                    var path = Path()
                    path.move(to: center)
                    path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
                    path.closeSubpath()
                    let jackpot = Self.slices[index].chips >= 1000
                    let color = jackpot ? Theme.coral : (index.isMultiple(of: 2) ? Theme.brass : Theme.woodPanel)
                    context.fill(path, with: .color(color))
                    context.stroke(path, with: .color(Theme.woodEdge), lineWidth: 1.5)
                }
            }
            // Dilim yazıları.
            ForEach(Self.slices.indices, id: \.self) { index in
                let dark = index.isMultiple(of: 2) || Self.slices[index].chips >= 1000
                Text(Self.slices[index].chips.formatted())
                    .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(dark ? Theme.wood : Theme.cream)
                    .offset(y: -85)
                    .rotationEffect(.degrees(Double(index) * Self.sliceAngle))
            }
            Circle().strokeBorder(Theme.brassLight, lineWidth: 4)
            Circle().fill(Theme.wood).frame(width: 42, height: 42)
                .overlay(Circle().strokeBorder(Theme.brass, lineWidth: 2))
                .overlay(Image(systemName: "gift.fill").font(.system(size: 16)).foregroundStyle(Theme.brass))
        }
        .rotationEffect(.degrees(rotation))
        // Tepedeki ibre.
        .overlay(alignment: .top) {
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 26))
                .foregroundStyle(Theme.coral)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                .offset(y: -14)
        }
    }

    private func spin() {
        guard !spinning else { return }
        spinning = true
        Task {
            guard let result = await account.spin() else {
                spinning = false
                return
            }
            // Dilim tepedeki ibrenin altında dursun: en az 5 tam tur + dilimin açısı (dilim içinde küçük sapma).
            let jitter = Double.random(in: -0.3...0.3) * Self.sliceAngle
            let current = rotation.truncatingRemainder(dividingBy: 360)
            let target = rotation - current + 360 * 6 + (360 - Double(result.slice) * Self.sliceAngle) + jitter
            withAnimation(.timingCurve(0.15, 0.75, 0.2, 1, duration: 4.2)) { rotation = target }
            try? await Task.sleep(for: .seconds(4.3))
            account.apply(result)
            won = result
            revealSerial += 1
            spinning = false
        }
    }
}
