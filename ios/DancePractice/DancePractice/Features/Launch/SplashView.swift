//
//  SplashView.swift
//  DancePractice
//

import SwiftUI

/// The opening animation, played once over the app at launch.
///
/// Its first frame matches the static launch screen (`LaunchBackground` + `LaunchStar`,
/// set in Info.plist), so the switch from the system's launch screen is invisible.
/// The star hops, a ring sweeps around it, the name and tagline fade in, then `onFinish` is called.
struct SplashView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hop = false
    @State private var ringProgress: CGFloat = 0
    @State private var titleVisible = false
    @State private var taglineVisible = false

    /// The star's size in points; the same as the LaunchStar asset's, so the first frame lines up.
    private let starSize = CGSize(width: 200, height: 199)

    var body: some View {
        ZStack {
            Color(.launchBackground)
                .ignoresSafeArea()

            ZStack {
                SplashRing(progress: ringProgress, half: .back)
                Image(.launchStar)
                    .keyframeAnimator(initialValue: HopFrame(), trigger: hop) { star, frame in
                        star
                            .scaleEffect(x: frame.scaleX, y: frame.scaleY, anchor: .bottom)
                            .offset(y: frame.offsetY)
                    } keyframes: { _ in
                        KeyframeTrack(\.scaleY) {
                            CubicKeyframe(0.88, duration: 0.08)
                            CubicKeyframe(1.08, duration: 0.14)
                            CubicKeyframe(1.0, duration: 0.12)
                        }
                        KeyframeTrack(\.scaleX) {
                            CubicKeyframe(1.1, duration: 0.08)
                            CubicKeyframe(0.94, duration: 0.14)
                            CubicKeyframe(1.0, duration: 0.12)
                        }
                        KeyframeTrack(\.offsetY) {
                            CubicKeyframe(0, duration: 0.08)
                            CubicKeyframe(-30, duration: 0.16)
                            SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                        }
                    }
                SplashRing(progress: ringProgress, half: .front)
            }
            .frame(width: starSize.width, height: starSize.height)
            // An overlay, so the name and tagline don't push the star off the centre.
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    Text(verbatim: "Danzie")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .opacity(titleVisible ? 1 : 0)
                        .offset(y: titleVisible ? 0 : 12)
                    // Kept in English in every language, like the name: it's the brand's line.
                    Text(verbatim: "Dance at your own pace")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .opacity(taglineVisible ? 1 : 0)
                        .offset(y: taglineVisible ? 0 : 8)
                }
                .foregroundStyle(.white)
                .fixedSize()
                .offset(y: starSize.height + 24)
            }
        }
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            onFinish()
            return
        }
        hop.toggle()
        withAnimation(.easeInOut(duration: 0.5).delay(0.2)) { ringProgress = 1 }
        withAnimation(.easeOut(duration: 0.4).delay(0.5)) { titleVisible = true }
        withAnimation(.easeOut(duration: 0.4).delay(0.75)) { taglineVisible = true }
        // Long enough to read the tagline once it's in.
        try? await Task.sleep(for: .seconds(1.6))
        onFinish()
    }
}

/// One frame of the star's hop: a squash, a jump with a stretch, and a bouncy landing.
private struct HopFrame {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var offsetY: CGFloat = 0

}

/// The glowing ring around the star's waist, drawn as one sweep.
///
/// It is split into two halves so it can pass behind the star at the top and in front of it at
/// the bottom. An ellipse's path starts at its right edge and runs through the bottom first,
/// so the first half of the trim is the front and the second half is the back.
private struct SplashRing: View {
    enum Half { case front, back }

    let progress: CGFloat
    let half: Half

    var body: some View {
        let range: (CGFloat, CGFloat) = switch half {
        case .front: (0, min(progress, 0.5))
        case .back: (0.5, max(progress, 0.5))
        }
        Ellipse()
            .trim(from: range.0, to: range.1)
            .stroke(ringColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            .shadow(color: ringColor.opacity(0.8), radius: 6)
            .frame(width: 250, height: 64)
            .rotationEffect(.degrees(-12))
            .offset(y: 14)
            .allowsHitTesting(false)
    }

    private var ringColor: Color { Color(red: 0.70, green: 0.60, blue: 1.0) }
}

#Preview {
    SplashView {}
}
