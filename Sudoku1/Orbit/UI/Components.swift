//
//  Components.swift
//  Orbit Drop
//

import CoreGraphics
import SwiftUI

// MARK: - Buttons

struct PrimaryButton: View {
    var title: String
    var subtitle: String?
    var tint: Color = Theme.gold
    var icon: String?
    var action: () -> Void

    @State private var pressed = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon {
                    Image(systemName: icon)
                        .font(Theme.label(20, .bold))
                }
                VStack(spacing: 1) {
                    Text(title)
                        .font(Theme.display(22))
                    if let subtitle {
                        Text(subtitle)
                            .font(Theme.label(12, .medium))
                            .opacity(0.7)
                    }
                }
            }
            .foregroundStyle(Color.black.opacity(0.88))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.78)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: tint.opacity(0.45), radius: 18, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
            )
            .scaleEffect(pressed ? 0.96 : 1)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in withAnimation(.easeOut(duration: 0.08)) { pressed = true } }
                .onEnded { _ in withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { pressed = false } }
        )
    }
}

struct SecondaryButton: View {
    var title: String
    var icon: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let icon {
                    Image(systemName: icon).font(Theme.label(15, .bold))
                }
                Text(title).font(Theme.label(16, .bold))
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.09))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct CircleIconButton: View {
    var systemName: String
    var size: CGFloat = 40
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(Theme.label(size * 0.42, .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.white.opacity(0.10)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Stars

struct StarRow: View {
    var earned: Int
    var total: Int = 3
    var size: CGFloat = 22
    var spacing: CGFloat = 6
    /// 0...1 reveal progress; each star pops in turn.
    var reveal: CGFloat = 1

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<total, id: \.self) { index in
                let threshold = CGFloat(index) * 0.22
                let local = clamp((reveal - threshold) / 0.22, 0, 1)
                let filled = index < earned
                Image(systemName: filled ? "star.fill" : "star")
                    .font(Theme.label(size, .black))
                    .foregroundStyle(filled ? Theme.gold : Theme.inkFaint)
                    .shadow(color: filled ? Theme.gold.opacity(0.6 * local) : .clear, radius: 10)
                    .scaleEffect(filled ? 0.4 + 0.6 * easeOutBack(local) + 0.25 * pulse(local) : 1)
                    .opacity(filled ? Double(local) : 1)
            }
        }
    }
}

// MARK: - Panels

struct Panel<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(22)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Theme.panel.opacity(0.96))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
    }
}

struct StatTile: View {
    var label: String
    var value: String
    var tint: Color = Theme.ink

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(Theme.mono(21))
                .foregroundStyle(tint)
            Text(label)
                .font(Theme.label(10, .bold))
                .foregroundStyle(Theme.inkSoft)
                .textCase(.uppercase)
                .tracking(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }
}

struct ToggleRow: View {
    var title: String
    var icon: String
    @Binding var isOn: Bool
    var onChange: (Bool) -> Void

    var body: some View {
        Button {
            isOn.toggle()
            onChange(isOn)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(Theme.label(16, .bold))
                    .foregroundStyle(isOn ? Theme.gold : Theme.inkFaint)
                    .frame(width: 24)
                Text(title)
                    .font(Theme.label(15, .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Capsule()
                    .fill(isOn ? Theme.gold.opacity(0.9) : Color.white.opacity(0.14))
                    .frame(width: 46, height: 27)
                    .overlay(
                        Circle()
                            .fill(.white)
                            .padding(3)
                            .frame(width: 27, height: 27)
                            .offset(x: isOn ? 9.5 : -9.5)
                    )
                    .animation(.spring(response: 0.28, dampingFraction: 0.7), value: isOn)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Live background

/// The autoplaying board that sits behind the menu and level picker.
struct DemoBackdrop: View {
    var world: GameWorld

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas(opaque: true, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                world.step(now: timeline.date.timeIntervalSinceReferenceDate, size: size)
                GameRenderer.draw(world: world, context: context, size: size, dimmed: true)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
