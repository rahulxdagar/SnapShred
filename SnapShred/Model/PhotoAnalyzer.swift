//
//  PhotoAnalyzer.swift
//  SnapShred
//

import CoreGraphics
import Foundation
import FoundationModels
import ImageIO
import Vision

/// Turns one image into a ``SmartHint``, entirely on device.
///
/// Vision does the quick work first: an aesthetics score that spots dark or blurry
/// frames, and text recognition for screenshots and other text-heavy images. The
/// on-device language model then gets those findings along with the image itself, or
/// with Vision's scene labels on devices whose model can't see images.
nonisolated struct PhotoAnalyzer: Sendable {
    struct Input: Sendable {
        var image: CGImage
        var orientation: CGImagePropertyOrientation = .up
        var creationDate: Date?
        var isScreenshot = false
        /// Set for videos, whose poster frame is what gets analyzed.
        var videoDuration: TimeInterval?
    }

    let model: SystemLanguageModel

    init(model: SystemLanguageModel = .default) {
        self.model = model
    }

    /// Whether the model can look at the image itself rather than a description of it.
    var canSeeImages: Bool { model.capabilities.contains(.vision) }

    /// Returns `nil` when the model won't describe this image, for example because it
    /// tripped a guardrail. Throws for passing problems, like rate limits, worth retrying.
    @concurrent
    func hint(for input: Input) async throws -> SmartHint? {
        let canSeeImages = canSeeImages
        let details = await details(for: input, describeScene: !canSeeImages)
        try Task.checkCancellation()

        let session = LanguageModelSession(model: model, instructions: Self.instructions)
        do {
            let response = try await session.respond(generating: SmartHint.self, options: Self.options) {
                details
                if canSeeImages {
                    Attachment(input.image, orientation: input.orientation)
                }
            }
            return response.content.normalized
        } catch let error as LanguageModelError {
            if Self.isPermanent(error) { return nil }
            throw error
        } catch is GeneratedContent.ParsingError {
            return nil
        }
    }

    // MARK: Prompt

    static let instructions = """
        You help someone tidy up the photos and screenshots on their iPhone. For each image, say what it is and \
        whether they'd likely keep it or shred it.

        Usually clutter (shred): one-time and verification codes, tickets and boarding passes for dates that have \
        passed, order confirmations and delivery updates once they've arrived, accidental shots (pocket, floor, dark, \
        badly blurred), memes and social posts saved for a laugh, directions to a place.
        Usually worth keeping (keep): people, pets, places, nature, trips and events; recipes; notes with information \
        that stays useful, like addresses, passwords or instructions; important documents.
        Conversations with friends or family: unsure.
        When it could go either way, say unsure. Never mention any code, name or number that appears in the image.
        """

    /// Greedy sampling gives the same answer for the same photo every time.
    static let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 80)

    /// The most recognized text passed to the model; enough to tell what a screenshot is.
    static let textLimit = 700

    /// What Vision found, written as the prompt for the language model.
    func details(for input: Input, describeScene: Bool, now: Date = .now) async -> String {
        var lines: [String] = []

        let today = now.formatted(.dateTime.year().month(.wide).day().locale(Self.promptLocale))
        if let date = input.creationDate {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = Self.promptLocale
            formatter.unitsStyle = .full
            lines.append("Today is \(today). It was taken \(formatter.localizedString(for: date, relativeTo: now)).")
        } else {
            lines.append("Today is \(today).")
        }

        if input.isScreenshot {
            lines.append("It's a screenshot.")
        } else if let duration = input.videoDuration {
            let length = Duration.seconds(duration).formatted(.time(pattern: .minuteSecond))
            lines.append("It's a \(length) long video; this is its first frame.")
        } else {
            lines.append("It's a camera photo.")
        }

        let image = input.image
        let orientation = input.orientation
        let scores = try? await CalculateImageAestheticsScoresRequest().perform(on: image, orientation: orientation)
        if let scores, !scores.isUtility, scores.overallScore < -0.3 {
            lines.append("Image quality is poor (blurry, dark or badly framed).")
        }

        if describeScene {
            let labels = (try? await ClassifyImageRequest().perform(on: image, orientation: orientation)) ?? []
            let objects = labels.filter { $0.confidence > 0.3 }.prefix(6).map { $0.identifier.replacing("_", with: " ") }
            if !objects.isEmpty {
                lines.append("Objects detected: \(objects.joined(separator: ", ")).")
            }
        }

        if input.isScreenshot || scores?.isUtility == true {
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            let observations = (try? await request.perform(on: image, orientation: orientation)) ?? []
            let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            if !text.isEmpty {
                lines.append("Text in the image:\n\(text.prefix(Self.textLimit))")
            }
        }

        return lines.joined(separator: "\n")
    }

    /// The prompt is written in English, so dates in it are too.
    private static let promptLocale = Locale(identifier: "en_US")

    /// Errors that will happen again for the same image, so there's no point retrying.
    private static func isPermanent(_ error: LanguageModelError) -> Bool {
        switch error {
        case .guardrailViolation, .refusal, .unsupportedLanguageOrLocale, .contextSizeExceeded,
             .unsupportedTranscriptContent, .unsupportedCapability, .unsupportedGenerationGuide:
            true
        default:
            false
        }
    }
}
