//
//  HintBadge.swift
//  SnapShred
//

import SwiftUI

/// Apple Intelligence's take on a card, floating on glass like the card's other details.
struct HintBadge: View {
    let hint: SmartHint

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.footnote.weight(.bold))

            VStack(alignment: .leading, spacing: 1) {
                Text(hint.caption)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(hint.verdict.advice)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .foregroundStyle(.white)
        .padding(.leading, 13)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .glassEffect(.regular.tint(tint), in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Apple Intelligence: \(hint.caption). \(hint.verdict.advice).")
    }

    /// Strongly tinted, so white text holds up over bright screenshots.
    private var tint: Color {
        hint.verdict.tint?.opacity(0.85) ?? .black.opacity(0.5)
    }
}

/// Shown on the top card while Apple Intelligence is still looking at it.
struct HintPlaceholder: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.footnote.weight(.bold))
            .foregroundStyle(.white)
            .symbolEffect(.pulse, options: .repeating)
            .frame(width: 36, height: 36)
            .glassEffect(.regular.tint(.black.opacity(0.5)), in: .circle)
            .accessibilityLabel("Apple Intelligence is looking at this photo")
    }
}

#Preview {
    ZStack {
        AmbientBackground()
        VStack(spacing: 16) {
            HintBadge(hint: SmartHint(kind: .oneTimeCode, caption: "Bank sign-in code", verdict: .shred))
            HintBadge(hint: SmartHint(kind: .note, caption: "Cabin trip details", verdict: .keep))
            HintBadge(hint: SmartHint(kind: .chat, caption: "Dinner plans with friends", verdict: .unsure))
            HintPlaceholder()
        }
    }
}
