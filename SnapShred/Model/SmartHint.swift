//
//  SmartHint.swift
//  SnapShred
//

import FoundationModels
import SwiftUI

/// Apple Intelligence's read on a photo: what it is, and whether it looks worth keeping.
///
/// The model fills this in directly through guided generation, so the property order
/// matters: it names the kind and writes the caption before it gives a verdict.
@Generable
nonisolated struct SmartHint: Codable, Hashable, Sendable {
    @Guide(description: "What the image mainly shows")
    var kind: Kind

    @Guide(description: "A short, specific caption of what the image shows, two to five words, like a photo title. Never quote a code, name or number from the image. Examples: 'Bank sign-in code', 'Expired boarding pass', 'Accidental pocket shot'")
    var caption: String

    @Guide(description: "keep if they'd likely want it later, shred if it's clutter, unsure if it could go either way")
    var verdict: Verdict

    @Generable
    enum Kind: String, Codable, CaseIterable, Sendable {
        case oneTimeCode, receipt, ticket, chat, socialPost, meme, directions, note, document, accidental, memory, other
    }

    @Generable
    enum Verdict: String, Codable, Sendable {
        case keep, shred, unsure
    }

    /// Bump when the prompt or the shape of a hint changes, so saved hints are worked out again.
    static let version = 1

    /// Tidies the model's output for display, and never suggests shredding a memory.
    var normalized: SmartHint {
        var hint = self
        var caption = caption.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ".\"'")))
        if let first = caption.first {
            caption = first.uppercased() + caption.dropFirst()
        }
        hint.caption = caption.isEmpty ? kind.category.title : caption
        if kind == .memory, verdict == .shred {
            hint.verdict = .unsure
        }
        return hint
    }
}

// MARK: Presentation

extension SmartHint.Verdict {
    /// One line of advice shown under the caption.
    var advice: String {
        switch self {
        case .shred: "Probably safe to shred"
        case .keep: "Worth keeping"
        case .unsure: "Could go either way"
        }
    }

    var tint: Color? {
        switch self {
        case .shred: .shred
        case .keep: .keep
        case .unsure: nil
        }
    }
}

extension SmartHint.Kind {
    var category: SmartHint.Category {
        switch self {
        case .oneTimeCode: .codes
        case .ticket: .tickets
        case .receipt: .receipts
        case .socialPost, .meme: .memes
        case .directions: .directions
        case .accidental: .accidental
        case .chat: .chats
        case .note, .document: .notes
        case .memory: .memories
        case .other: .other
        }
    }
}

extension SmartHint {
    /// How the screenshot sorter groups hints. Groups that are usually clutter come first.
    enum Category: String, CaseIterable, Identifiable, Hashable {
        case codes, tickets, receipts, memes, directions, accidental, chats, notes, memories, other

        var id: Self { self }

        var title: String {
            switch self {
            case .codes: "Sign-in Codes"
            case .tickets: "Tickets & Passes"
            case .receipts: "Receipts & Orders"
            case .memes: "Memes & Posts"
            case .directions: "Maps & Directions"
            case .accidental: "Accidental Shots"
            case .chats: "Conversations"
            case .notes: "Notes & Documents"
            case .memories: "Photos"
            case .other: "Everything Else"
            }
        }

        var blurb: String {
            switch self {
            case .codes: "One-time codes stop working within minutes."
            case .tickets: "Passes for trips and events that are over."
            case .receipts: "Order confirmations and delivery updates."
            case .memes: "Saved for a laugh, rarely opened again."
            case .directions: "Routes to places you've already been."
            case .accidental: "Pocket shots, dark frames and heavy blur."
            case .chats: "Messages you might want to look back on."
            case .notes: "Details like addresses, passwords and recipes."
            case .memories: "People, places and moments."
            case .other: "Things that didn't fit anywhere else."
            }
        }

        var systemImage: String {
            switch self {
            case .codes: "key.fill"
            case .tickets: "ticket"
            case .receipts: "receipt"
            case .memes: "face.smiling"
            case .directions: "map"
            case .accidental: "camera.metering.unknown"
            case .chats: "bubble.left.and.bubble.right"
            case .notes: "doc.text"
            case .memories: "photo"
            case .other: "questionmark.square.dashed"
            }
        }
    }
}
