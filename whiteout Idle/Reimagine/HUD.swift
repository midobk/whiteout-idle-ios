//
//  HUD.swift
//  whiteout Idle
//
//  Minimal HUD direction for the reimagining: thin material capsules, one
//  primary action, and a soft vignette. No dashboards.
//

import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

struct HUDView: View {
    let m: HUDModel

    var body: some View {
        ZStack {
            RadialGradient(colors: [.clear, .black.opacity(0.38)], center: .center, startRadius: 230, endRadius: 660)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    if !m.cash.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "banknote.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Color(hex: 0x5CD873))
                            Text(m.cash)
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                        .background(Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
                    }
                    if let mode = m.mode { chip(mode, icon: "map.fill") }
                    Spacer()
                    circle("bag.fill")
                    circle("gearshape.fill")
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)

                Spacer()

                if let d = m.dialogue {
                    dialogue(d)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                } else {
                    VStack(spacing: 12) {
                        if let o = m.objective { chip(o, icon: "target") }
                        if let b = m.button { primary(b) }
                    }
                    .padding(.bottom, 26)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func chip(_ text: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }

    private func circle(_ icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
            .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }

    private func primary(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .padding(.vertical, 15)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFA23A), Color(hex: 0xF2701E)],
                                                       startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
            .shadow(color: Color(hex: 0xF2701E).opacity(0.45), radius: 14, y: 6)
    }

    private func dialogue(_ d: HUDModel.Dialogue) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(d.name.uppercased())
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(Color(hex: 0xFFC24A))
            Text(d.line)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }
}
