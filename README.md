# SnapShred

**Tinder for your camera roll.** SnapShred shows your photos one at a time — swipe right to keep, swipe left to shred. When you're done, review the pile and delete everything in one tap.

Built with SwiftUI and the iOS 27 **Liquid Glass** design language. On devices with Apple Intelligence, an on-device model points out the clutter for you.

<p align="center">
  <img src="docs/screenshots/welcome.png" width="250" alt="SnapShred welcome screen">
  &nbsp;
  <img src="docs/screenshots/deck.png" width="250" alt="A boarding pass screenshot with a smart hint saying it's probably safe to shred">
  &nbsp;
  <img src="docs/screenshots/sorter.png" width="250" alt="Sort Screenshots grouping sign-in codes and tickets">
</p>

## Features

- **Swipe to decide** — left to shred, right to keep, up to keep *and* favorite, down to decide later. Cards tilt, fly and spring back with physical, velocity-aware motion.
- **Smart hints** — Apple Intelligence looks at the next few cards before they reach the top and labels each one, like *Boarding pass for a flight · Probably safe to shred* or *Recipe for lemon bars · Worth keeping*. Accidental pocket shots, blurry frames and dark photos are flagged too. Hints are suggestions only; you still make every call. Turn them off under **Options › Apple Intelligence**.
- **Sort Screenshots** — on the Screenshots and Old Screenshots decks, the wand button reads every screenshot and groups them: sign-in codes, tickets and passes, receipts and orders, memes and posts, maps, conversations, notes and documents. Send a whole group to the Shred Bin in one tap, or open it and pick. Apple Intelligence's suggestions start out selected.
- **Nothing is deleted until you confirm** — swiped-left photos wait in the **Shred Bin**. Tap any photo to rescue it, or long-press to preview.
- **One-tap cleanup** — delete the whole bin at once, with an estimate of the storage you'll free. Deleted items go to *Recently Deleted* for 30 days.
- **Undo** — brings the last card back from the side it left.
- **Picks up where you left off** — decisions are saved, so reviewed photos never come back.
- **Focused decks** — All Photos, On This Day, Screenshots, Old Screenshots (30+ days), Selfies, Live Photos, Videos, or any of your own albums, sorted newest or oldest first.
- **Motion on the card** — videos loop silently (tap the speaker to hear them) and Live Photos play once when they reach the top.
- **Full-screen viewer** — tap a card to zoom in; pinch, pan and double-tap, then shred, keep or favorite right there.
- **Lifetime stats** — total items shredded and space freed.
- **Liquid Glass everywhere** — interactive glass controls that react as you drag, glass metadata pills and verdict stamps, and an ambient backdrop of the current photo that washes red or green with your swipe.
- **Haptics and accessibility** — haptic feedback on every decision, plus VoiceOver actions to keep, shred or favorite. VoiceOver reads each card's smart hint too.

## Requirements

- iOS 27.0+
- Xcode 27+
- For smart hints and Sort Screenshots: a device with Apple Intelligence turned on. Everything else works without it, and the Apple Intelligence options only appear where it's available. In the simulator, hints use your Mac's Apple Intelligence.

## Getting Started

1. Clone the repo and open `SnapShred.xcodeproj`.
2. In **Signing & Capabilities**, choose your own development team.
3. Run on a device or the iOS 27 simulator and grant photo library access.

No third-party dependencies.

## Project Structure

```
SnapShred/
├── SnapShredApp.swift          # App entry, routes between welcome and deck
├── Model/
│   ├── SwipeSession.swift      # Deck, shred bin, undo and stats
│   ├── DecisionStore.swift     # Persists every decision to disk
│   ├── PhotoService.swift      # PhotoKit image loading, deletion, favorites
│   ├── LibraryFilter.swift     # Filters and sort order
│   ├── LibraryAuthorization.swift
│   ├── SwipeDecision.swift     # Keep / shred / favorite and theme colors
│   ├── SmartHint.swift         # What Apple Intelligence makes of a photo, and its groups
│   ├── PhotoAnalyzer.swift     # Vision + Foundation Models: one image in, one hint out
│   └── SmartHints.swift        # Hint queue, deck prefetching and the on-disk cache
└── Views/
    ├── WelcomeView.swift       # Onboarding and permission request
    ├── DeckScreen.swift        # Card stack, drag gesture, controls, toolbar
    ├── PhotoCard.swift         # A single card with glass badges, hint and stamps
    ├── PhotoViewer.swift       # Full-screen zoomable viewer
    ├── ScreenshotSorterView.swift  # Sort Screenshots: groups, bulk shred, pick-and-choose
    ├── ReviewBinView.swift     # Review, restore and delete
    ├── CompletionView.swift    # "All caught up" summary
    └── Components/             # AssetImage, AmbientBackground, GlassActionButton,
                                # HintBadge, CardVideoPlayer, CardLivePhoto, ZoomableContainer
```

## How Smart Hints Work

Each photo goes through two on-device steps in [`PhotoAnalyzer`](SnapShred/Model/PhotoAnalyzer.swift):

1. **Vision** scores the image's aesthetics, which catches dark, blurry and badly framed shots, and reads the text in screenshots and other text-heavy images.
2. The **Foundation Models** framework's on-device model gets those findings plus the image itself, and fills in a `@Generable` [`SmartHint`](SnapShred/Model/SmartHint.swift): a kind (sign-in code, ticket, receipt, memory and so on), a short caption and a keep / shred / unsure verdict. On devices whose model can't take images, it gets Vision's scene labels instead.

Greedy sampling gives the same answer for the same photo every time. Results are saved, so each photo is only analyzed once, and the top of the deck always goes before the screenshot sorter's longer list. When the model calls a photo a memory, meaning people, places or moments, the hint never says shred.

## Privacy

SnapShred works entirely on device. Your photos never leave your phone, and nothing is deleted without iOS's own confirmation prompt.

Smart hints use only the on-device Apple Intelligence model and Vision. No photo, screenshot or recognized text is sent anywhere, including Private Cloud Compute.

## Roadmap

- Duplicate and similar-photo detection
- Smart decks: largest files first, and an Accidental Shots deck built from smart hints
- Smart hints written in the user's language
- Daily goals, streaks and a Home Screen widget
