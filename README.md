# PhotoFilter

A lightweight iOS photo-editing app built with **SwiftUI**, **Core Image**, and **Combine**. Select a photo from your camera roll, apply one of five filter presets, fine-tune with sliders, undo/redo your edits, and save back to your library.

---

## Features

| Feature | Details |
|---|---|
| Photo picker | `PhotosUI.PhotosPicker` (wraps `PHPickerViewController`) — no full library access required |
| Filter pipeline | 5 Core Image filters: Brightness · Contrast · Vivid (saturation) · Vignette · Custom Sepia |
| Preview strip | Horizontally scrollable thumbnail row — all previews rendered concurrently on load |
| Sliders | Per-filter intensity sliders; slider drag is coalesced into a single undo step |
| Undo / Redo | Command pattern (`FilterCommand` protocol) — unlimited history |
| Save | `PHPhotoLibrary.performChanges` writes the rendered `UIImage` to the camera roll |
| Async processing | All CIContext rendering runs on detached `Task` workers (Metal-backed); main thread never blocked |

---

## Architecture

```
PhotoFilter/
├── App/
│   └── PhotoFilterApp.swift          @main entry point
├── Views/
│   ├── ContentView.swift             Root view — navigation, toolbar, layout
│   ├── FilterPreviewStrip.swift      Horizontal thumbnail scroll + FilterThumbnailStyle ViewModifier
│   └── FilterControlPanel.swift      Per-filter sliders + SliderRow component
├── ViewModel/
│   └── PhotoEditorViewModel.swift    @MainActor MVVM hub — filter state, undo stack, save
└── Model/
    ├── FilterPipeline.swift          CIFilter chain; Metal CIContext; async apply/applyPreset
    └── CIFilterExtension.swift       PhotoFilter enum, FilterParameters struct, orientation helper
```

### MVVM data flow

```
User taps filter thumbnail
        │
        ▼
ContentView / FilterPreviewStrip
        │   viewModel.commit { $0 = FilterParameters.defaults(for: filter) }
        ▼
PhotoEditorViewModel  (@MainActor @Published var parameters)
        │   Combine $parameters .debounce(40ms) → scheduleRender(_:)
        ▼
FilterPipeline.apply(parameters:to:)   [Task.detached / Metal GPU]
        │
        ▼
viewModel.renderedImage  →  ContentView re-renders
```

### Undo / redo — command pattern

`FilterCommand` is a two-value struct (`previousState`, `nextState`), both of type `FilterParameters`. The ViewModel holds two `[ParameterChangeCommand]` stacks.

- **Slider drag** — `beginSliderEdit()` snapshots the baseline; `endSliderEdit()` pushes one coalesced command for the entire gesture, keeping the history short.
- **Filter selection / reset** — `commit {}` records an instant command.

### Custom Sepia filter

Rather than the stock `CISepiaTone`, the pipeline uses a two-stage approach:

1. `CIColorControls` — partial desaturation proportional to intensity.
2. `CIColorMatrix` — hand-tuned per-channel scaling (R: 1.0, G: reduced, B: heavily reduced) plus a warm additive bias on R and G channels.

This produces a warmer, more cinematic tone with a controllable strength.

---

## Requirements

- Xcode 15.4 +
- iOS 16.0 + (device or simulator)
- Swift 5.9

---

## Getting Started

### 1. Generate the Xcode project (recommended)

Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) once:

```bash
brew install xcodegen
```

Then generate and open:

```bash
cd PhotoFilter
xcodegen generate
open PhotoFilter.xcodeproj
```

### 2. Manual Xcode project (alternative)

1. Open Xcode → **File → New → Project** → **iOS App**
2. Name: `PhotoFilter`, Interface: **SwiftUI**, Language: **Swift**
3. Delete the boilerplate `ContentView.swift` Xcode creates
4. Drag all files from `PhotoFilter/` into the project navigator
5. Add `NSPhotoLibraryUsageDescription` and `NSPhotoLibraryAddUsageDescription` keys to `Info.plist`

### 3. Build & run

Select a simulator or connected device and press **⌘R**.

> **Note:** The photo picker and camera-roll save require a real device for full testing. The filter pipeline and preview strip work in the simulator.

---

## Permissions (Info.plist keys)

These are pre-configured in `project.yml` for XcodeGen:

| Key | Purpose |
|---|---|
| `NSPhotoLibraryUsageDescription` | Read access for selecting photos |
| `NSPhotoLibraryAddUsageDescription` | Write access for saving edited photos |

---

## Project decisions

**Why `@unchecked Sendable` on `FilterPipeline`?**  
`CIContext` is documented as thread-safe but not yet annotated `Sendable` in the SDK. The `@unchecked` annotation suppresses the warning without wrapping the context in an actor, avoiding unnecessary synchronisation overhead on the hot render path.

**Why debounce instead of throttle?**  
Debouncing (`40 ms`) cancels in-flight renders while the slider is moving and fires exactly once after the user pauses. Throttling would fire continuously and queue up renders that are immediately stale.

**Why `makeThumbnail` runs on the main actor?**  
`UIGraphicsImageRenderer` can run anywhere; the thumbnail is tiny (140 px) so the synchronous draw takes < 1 ms and does not justify a detached task.
