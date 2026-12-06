//
//  ScreenshotSorterView.swift
//  SnapShred
//

import Photos
import SwiftUI

/// A screenshot together with what Apple Intelligence made of it.
struct SortedScreenshot: Identifiable {
    let asset: PHAsset
    let hint: SmartHint
    var id: String { asset.localIdentifier }
}

/// Apple Intelligence reads every screenshot left in the deck and groups them, so a
/// whole pile of old codes or tickets can go to the Shred Bin in one go.
struct ScreenshotSorterView: View {
    @Environment(SwipeSession.self) private var session
    @Environment(SmartHints.self) private var hints
    @Environment(\.dismiss) private var dismiss

    @State private var screenshots: [PHAsset] = []
    @State private var isLoaded = false
    @State private var path: [SmartHint.Category] = []
    @State private var movedCount = 0
    @State private var lastMoved: Int?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if !isLoaded {
                    ProgressView()
                } else if screenshots.isEmpty {
                    ContentUnavailableView(
                        "Nothing to Sort",
                        systemImage: "checkmark",
                        description: Text("Every screenshot in \(session.filter.title) already has a verdict.")
                    )
                } else {
                    groupList
                }
            }
            .navigationTitle("Sort Screenshots")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(for: SmartHint.Category.self) { category in
                SorterGroupView(category: category, items: items(in: category)) { selected in
                    move(selected)
                    path.removeAll()
                }
            }
        }
        .task {
            screenshots = session.undecidedAssets()
            isLoaded = true
            hints.analyze(screenshots)
        }
        .onDisappear { hints.stopAnalyzing() }
        .sensoryFeedback(.success, trigger: movedCount)
    }

    // MARK: Groups

    private var sorted: [SortedScreenshot] {
        screenshots.compactMap { asset in
            hints.hint(for: asset).map { SortedScreenshot(asset: asset, hint: $0) }
        }
    }

    private var groups: [(category: SmartHint.Category, items: [SortedScreenshot])] {
        let byCategory = Dictionary(grouping: sorted) { $0.hint.kind.category }
        return SmartHint.Category.allCases.compactMap { category in
            byCategory[category].map { (category, $0) }
        }
    }

    private func items(in category: SmartHint.Category) -> [SortedScreenshot] {
        sorted.filter { $0.hint.kind.category == category }
    }

    private var groupList: some View {
        ScrollView {
            VStack(spacing: 14) {
                status
                ForEach(groups, id: \.category) { group in
                    GroupCard(category: group.category, items: group.items) {
                        move(group.items.filter { $0.hint.verdict == .shred }.map(\.asset))
                    }
                    .transition(.scale(0.95).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .animation(.smooth, value: groups.map(\.items.count))
        }
    }

    private func move(_ assets: [PHAsset]) {
        guard !assets.isEmpty else { return }
        let ids = Set(assets.map(\.localIdentifier))
        withAnimation(.snappy) {
            session.shred(assets)
            screenshots.removeAll { ids.contains($0.localIdentifier) }
            movedCount += assets.count
            lastMoved = assets.count
        }
    }

    // MARK: Status

    private var status: some View {
        let total = screenshots.count
        let finished = screenshots.count { hints.isFinished($0) }
        let failed = screenshots.count { hints.hasFailed($0) }
        let isWorking = hints.isActive && hints.isWorking && finished + failed < total
        // Anything not read yet once work stops, whether it failed or was never reached.
        let unread = isWorking ? 0 : total - finished

        return VStack(alignment: .leading, spacing: 10) {
            Label {
                Text(isWorking ? "Reading your screenshots…" : "Sorted \(sorted.count.formatted()) screenshots")
                    .font(.headline)
            } icon: {
                Image(systemName: "sparkles")
                    .symbolEffect(.pulse, options: .repeating, isActive: isWorking)
            }

            if isWorking {
                ProgressView(value: Double(finished + failed), total: Double(max(total, 1)))
                    .tint(.accentColor)
                Text("\(finished.formatted()) of \(total.formatted()). Apple Intelligence runs on this iPhone, so your screenshots never leave it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text(summary(unread: unread))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !isWorking, unread > 0, hints.isActive {
                Button("Try Again", systemImage: "arrow.clockwise") {
                    hints.resume()
                    hints.analyze(screenshots)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func summary(unread: Int) -> String {
        var parts: [String] = []
        if let lastMoved {
            parts.append("Moved \(lastMoved.formatted()) to the Shred Bin.")
        }
        if unread > 0 {
            parts.append("Couldn't read \(unread.formatted()) right now.")
        }
        parts.append("Nothing is deleted until you confirm in the Shred Bin.")
        return parts.joined(separator: " ")
    }
}

// MARK: - Group Card

private struct GroupCard: View {
    let category: SmartHint.Category
    let items: [SortedScreenshot]
    let shredSuggested: () -> Void

    private var suggested: Int {
        items.count { $0.hint.verdict == .shred }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: category) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    thumbnails
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if suggested > 0 {
                Button(action: shredSuggested) {
                    Label("Shred \(suggested.formatted())", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(.shred)
                .accessibilityLabel("Move \(suggested) \(category.title) to the Shred Bin")
            } else {
                Label("Worth keeping", systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.keep)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: category.systemImage)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .glassEffect(.regular.tint(tint.opacity(0.55)), in: .circle)

            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                    .font(.headline)
                Text(category.blurb)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Text(items.count, format: .number)
                .font(.title3.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText(value: Double(items.count)))
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }

    private var tint: Color {
        suggested > 0 ? .shred : .keep
    }

    private var thumbnails: some View {
        let shown = items.prefix(5)
        let extra = items.count - shown.count
        return HStack(spacing: 6) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                AssetImage(asset: item.asset)
                    .aspectRatio(0.62, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    .overlay {
                        if index == shown.count - 1, extra > 0 {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(.black.opacity(0.55))
                            Text("+\(extra.formatted())")
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
                    }
            }
            // Keeps thumbnails the same size whether a group has one item or five.
            ForEach(shown.count..<5, id: \.self) { _ in
                Color.clear.aspectRatio(0.62, contentMode: .fit)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Group Detail

/// Every screenshot in one group. Apple Intelligence's suggestions start out selected.
private struct SorterGroupView: View {
    let category: SmartHint.Category
    let items: [SortedScreenshot]
    let shred: ([PHAsset]) -> Void

    /// Items whose selection differs from the suggestion, so new arrivals start out as suggested.
    @State private var flipped: Set<String> = []

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    private func isSelected(_ item: SortedScreenshot) -> Bool {
        (item.hint.verdict == .shred) != flipped.contains(item.id)
    }

    private var selected: [SortedScreenshot] {
        items.filter(isSelected)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Label("Tap to choose what goes to the Shred Bin. Apple Intelligence's suggestions are already picked.", systemImage: "sparkles")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(items) { item in
                        cell(item)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle(category.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if selected.count == items.count {
                    Button("Deselect All") { setAll(false) }
                } else {
                    Button("Select All") { setAll(true) }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                shred(selected.map(\.asset))
            } label: {
                Label(selected.isEmpty ? "Select Screenshots" : "Shred \(selected.count.formatted())", systemImage: "trash.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(.shred)
            .controlSize(.extraLarge)
            .disabled(selected.isEmpty)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .sensoryFeedback(.selection, trigger: flipped)
    }

    private func cell(_ item: SortedScreenshot) -> some View {
        let isOn = isSelected(item)
        return Button {
            if flipped.contains(item.id) { flipped.remove(item.id) } else { flipped.insert(item.id) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                AssetImage(asset: item.asset)
                    .aspectRatio(0.62, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isOn ? Color.shred : .clear, lineWidth: 3)
                    }
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(.title3.weight(.semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, isOn ? Color.shred : .black.opacity(0.25))
                            .padding(6)
                    }
                Text(item.hint.caption)
                    .font(.caption)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .opacity(isOn ? 1 : 0.75)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(isOn ? "Don't Shred" : "Shred", systemImage: isOn ? "heart" : "trash") {
                if flipped.contains(item.id) { flipped.remove(item.id) } else { flipped.insert(item.id) }
            }
        } preview: {
            AssetImage(asset: item.asset, style: .fitOverBlur)
                .frame(width: 320, height: 600)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.hint.caption). \(item.hint.verdict.advice)")
        .accessibilityValue(isOn ? "Selected for shredding" : "Not selected")
        .accessibilityAddTraits(.isButton)
    }

    private func setAll(_ on: Bool) {
        flipped = Set(items.filter { (($0.hint.verdict == .shred) != on) }.map(\.id))
    }
}
