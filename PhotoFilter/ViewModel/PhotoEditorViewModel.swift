import SwiftUI
import Combine
import Photos
import PhotosUI

// MARK: - Command Pattern

/// Represents a reversible filter-parameter change for the undo/redo stack.
protocol FilterCommand {
    var previousState: FilterParameters { get }
    var nextState: FilterParameters { get }
}

struct ParameterChangeCommand: FilterCommand {
    let previousState: FilterParameters
    let nextState: FilterParameters
}

// MARK: - ViewModel

@MainActor
final class PhotoEditorViewModel: ObservableObject {

    // MARK: Published State

    /// Original unmodified image loaded from the photo library.
    @Published private(set) var sourceImage: UIImage?

    /// Current rendered output of the filter pipeline.
    @Published private(set) var renderedImage: UIImage?

    /// Live filter parameters; mutated by UI controls and observed for re-renders.
    @Published var parameters: FilterParameters = .init()

    /// Thumbnail-sized preview of each filter preset, generated once on image load.
    @Published private(set) var filterPreviews: [PhotoFilter: UIImage] = [:]

    @Published private(set) var isRendering  = false
    @Published private(set) var canUndo      = false
    @Published private(set) var canRedo      = false
    @Published var showSaveSuccess           = false
    @Published var saveError: Error?

    // MARK: Private

    private let pipeline = FilterPipeline()
    private var undoStack: [ParameterChangeCommand] = []
    private var redoStack: [ParameterChangeCommand] = []

    /// Snapshot taken when a slider drag begins; enables coalesced undo (one
    /// undo step per drag gesture, not one per tick).
    private var sliderDragBaseline: FilterParameters?

    private var renderTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    // MARK: Init

    init() {
        // Debounce rapid slider changes so we don't flood the pipeline.
        $parameters
            .removeDuplicates()
            .debounce(for: .milliseconds(40), scheduler: RunLoop.main)
            .sink { [weak self] params in self?.scheduleRender(params) }
            .store(in: &cancellables)
    }

    // MARK: - Photo Loading

    func loadImage(_ image: UIImage) {
        sourceImage  = image
        renderedImage = image
        parameters   = .init()
        filterPreviews.removeAll()
        undoStack.removeAll()
        redoStack.removeAll()
        syncControlState()
        Task { await generatePreviews(for: image) }
    }

    // MARK: - Slider Edit Lifecycle

    /// Call when a slider's `onEditingChanged` fires with `true`.
    func beginSliderEdit() {
        sliderDragBaseline = parameters
    }

    /// Mutates `parameters` without pushing an undo step — used during live drag.
    func updateLive(_ update: (inout FilterParameters) -> Void) {
        update(&parameters)
    }

    /// Call when a slider's `onEditingChanged` fires with `false`.
    /// Pushes a single coalesced undo step for the entire drag.
    func endSliderEdit() {
        guard let baseline = sliderDragBaseline, baseline != parameters else { return }
        pushCommand(previous: baseline, next: parameters)
        sliderDragBaseline = nil
    }

    // MARK: - Instant Commits (filter selection, reset)

    /// Commits a discrete parameter mutation with an immediate undo record.
    func commit(_ update: (inout FilterParameters) -> Void) {
        let before = parameters
        update(&parameters)
        guard before != parameters else { return }
        pushCommand(previous: before, next: parameters)
    }

    // MARK: - Undo / Redo

    func undo() {
        guard let cmd = undoStack.popLast() else { return }
        redoStack.append(cmd)
        parameters = cmd.previousState
        syncControlState()
    }

    func redo() {
        guard let cmd = redoStack.popLast() else { return }
        undoStack.append(cmd)
        parameters = cmd.nextState
        syncControlState()
    }

    // MARK: - Save

    func saveToPhotoLibrary() {
        guard let image = renderedImage ?? sourceImage else { return }
        Task {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                showSaveSuccess = true
            } catch {
                saveError = error
            }
        }
    }

    // MARK: - Private Helpers

    private func pushCommand(previous: FilterParameters, next: FilterParameters) {
        undoStack.append(ParameterChangeCommand(previousState: previous, nextState: next))
        redoStack.removeAll()
        syncControlState()
    }

    private func syncControlState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func scheduleRender(_ params: FilterParameters) {
        guard let source = sourceImage else { return }
        renderTask?.cancel()
        renderTask = Task {
            isRendering = true
            let result = await pipeline.apply(parameters: params, to: source)
            guard !Task.isCancelled else { return }
            renderedImage = result
            isRendering   = false
        }
    }

    /// Generates thumbnail previews for every filter, concurrently.
    private func generatePreviews(for image: UIImage) async {
        let thumb = makeThumbnail(image, maxDimension: 140)
        let pipeline = self.pipeline

        await withTaskGroup(of: (PhotoFilter, UIImage).self) { group in
            for filter in PhotoFilter.allCases {
                group.addTask {
                    let preview = await pipeline.applyPreset(filter, to: thumb)
                    return (filter, preview)
                }
            }
            var result: [PhotoFilter: UIImage] = [:]
            for await (filter, preview) in group {
                result[filter] = preview
            }
            self.filterPreviews = result
        }
    }

    /// Fast synchronous downscale — thumbnail generation only needs a tiny image.
    private func makeThumbnail(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let scale = min(maxDimension / image.size.width, maxDimension / image.size.height, 1.0)
        guard scale < 1.0 else { return image }
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
