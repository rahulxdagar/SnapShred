//
//  SmartHints.swift
//  SnapShred
//

import FoundationModels
import Photos

/// Works out Apple Intelligence hints one photo at a time, and remembers them.
///
/// Cards near the top of the deck always go first; the screenshot sorter's longer
/// list fills in behind them. Hints are saved to disk, so each photo is analyzed once.
@Observable
final class SmartHints {
    enum Availability: Equatable {
        case available
        /// Apple Intelligence is turned off in Settings.
        case turnedOff
        /// The model is still downloading.
        case preparing
        /// This device can't run Apple Intelligence.
        case unsupported
    }

    /// The user's switch for the whole feature.
    var isEnabled = UserDefaults.standard.object(forKey: SmartHints.enabledKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { resume() } else { stopWorker() }
        }
    }

    var availability: Availability {
        switch model.availability {
        case .available: .available
        case .unavailable(.appleIntelligenceNotEnabled): .turnedOff
        case .unavailable(.modelNotReady): .preparing
        case .unavailable: .unsupported
        }
    }

    /// Whether hints should be shown and worked out right now.
    var isActive: Bool { isEnabled && availability == .available }

    /// Finished analyses by asset identifier. A `nil` hint means the model declined to describe the photo.
    private var results: [String: Analysis] = [:]
    /// Photos that failed for a passing reason, like a rate limit. Skipped until ``resume()``.
    private var failed: Set<String> = []

    /// The top of the deck, analyzed first.
    private var prefetched: [PHAsset] = []
    /// A longer list from the screenshot sorter, analyzed after the deck.
    private var requested: [PHAsset] = []
    private var urgentQueue: [PHAsset] = []
    private var backgroundQueue: [PHAsset] = []

    private var worker: Task<Void, Never>?
    private var workerID = UUID()
    private var saveTask: Task<Void, Never>?
    private var didPrune = false

    private let model = SystemLanguageModel.default
    private let analyzer: PhotoAnalyzer

    private static let enabledKey = "smartHintsEnabled"
    /// Matches the size the deck caches, so the top cards come straight from memory.
    private static let imageSize = CGSize(width: 1200, height: 1600)
    /// Stop after this many passing failures in a row; the model is likely busy.
    private static let failureLimit = 3

    private static let fileURL: URL = {
        let directory = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "hints.json")
    }()

    init() {
        analyzer = PhotoAnalyzer(model: model)
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? JSONDecoder().decode(Snapshot.self, from: data),
           saved.version == SmartHint.version {
            results = saved.results
        }
    }

    // MARK: Reading

    func hint(for asset: PHAsset) -> SmartHint? {
        results[asset.localIdentifier]?.hint
    }

    /// Whether the photo has been analyzed, even if the model had nothing to say.
    func isFinished(_ asset: PHAsset) -> Bool {
        results[asset.localIdentifier] != nil
    }

    func hasFailed(_ asset: PHAsset) -> Bool {
        failed.contains(asset.localIdentifier)
    }

    /// Whether photos are being analyzed right now. Turns false when the queue is
    /// empty, or after repeated failures until ``resume()``.
    var isWorking: Bool { worker != nil }

    /// Whether a hint is still on its way for this photo.
    func isPending(_ asset: PHAsset) -> Bool {
        isActive && isWorking && !isFinished(asset) && !hasFailed(asset)
    }

    // MARK: Requesting

    /// Analyzes these photos next, in order. Pass the top of the deck.
    func prefetch(_ assets: [PHAsset]) {
        prefetched = assets
        urgentQueue = assets.filter(needsWork)
        startWorker()
    }

    /// Analyzes all of these photos, after anything in the deck.
    func analyze(_ assets: [PHAsset]) {
        requested = assets
        backgroundQueue = assets.filter(needsWork)
        startWorker()
    }

    /// Drops the list given to ``analyze(_:)``. The deck keeps its hints coming.
    func stopAnalyzing() {
        requested = []
        backgroundQueue = []
    }

    /// Retries photos that failed earlier and picks up where things left off,
    /// for example when the app comes back to the foreground.
    func resume() {
        failed = []
        urgentQueue = prefetched.filter(needsWork)
        backgroundQueue = requested.filter(needsWork)
        startWorker()
    }

    // MARK: Working

    private func needsWork(_ asset: PHAsset) -> Bool {
        results[asset.localIdentifier] == nil && !failed.contains(asset.localIdentifier)
    }

    private func nextAsset() -> PHAsset? {
        while !urgentQueue.isEmpty {
            let asset = urgentQueue.removeFirst()
            if needsWork(asset) { return asset }
        }
        while !backgroundQueue.isEmpty {
            let asset = backgroundQueue.removeFirst()
            if needsWork(asset) { return asset }
        }
        return nil
    }

    private func startWorker() {
        guard worker == nil, isActive else { return }
        let id = UUID()
        workerID = id
        worker = Task {
            await work()
            if workerID == id { worker = nil }
        }
    }

    private func stopWorker() {
        worker?.cancel()
        worker = nil
        workerID = UUID()
    }

    private func work() async {
        var failuresInARow = 0
        while isActive, !Task.isCancelled, let asset = nextAsset() {
            let id = asset.localIdentifier
            guard let input = await PhotoService.shared.analysisInput(for: asset, targetSize: Self.imageSize) else {
                failed.insert(id)
                continue
            }
            do {
                let hint = try await analyzer.hint(for: input)
                results[id] = Analysis(hint: hint)
                failuresInARow = 0
                scheduleSave()
            } catch is CancellationError {
                return
            } catch {
                failed.insert(id)
                failuresInARow += 1
                if failuresInARow >= Self.failureLimit { return }
            }
        }
    }

    // MARK: Housekeeping

    /// Forgets hints for photos that have since been deleted. Runs once per launch.
    func pruneMissing() {
        guard !didPrune, !results.isEmpty else { return }
        didPrune = true
        let ids = Array(results.keys)
        var existing = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in
            existing.insert(asset.localIdentifier)
        }
        let missing = ids.filter { !existing.contains($0) }
        guard !missing.isEmpty else { return }
        for id in missing { results[id] = nil }
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            persist()
        }
    }

    func persist() {
        saveTask?.cancel()
        guard let data = try? JSONEncoder().encode(Snapshot(version: SmartHint.version, results: results)) else { return }
        let url = Self.fileURL
        Task.detached(priority: .utility) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: Storage

    private struct Analysis: Codable {
        var hint: SmartHint?
    }

    private struct Snapshot: Codable {
        var version: Int
        var results: [String: Analysis]
    }
}
