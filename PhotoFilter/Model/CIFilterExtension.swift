import CoreImage
import UIKit

// MARK: - Filter Types

/// Represents each available filter preset shown in the editor strip.
enum PhotoFilter: String, CaseIterable, Identifiable {
    case original   = "Original"
    case brightness = "Bright"
    case contrast   = "Contrast"
    case saturation = "Vivid"
    case vignette   = "Vignette"
    case sepia      = "Sepia"

    var id: String { rawValue }

    var systemIcon: String {
        switch self {
        case .original:   return "photo"
        case .brightness: return "sun.max.fill"
        case .contrast:   return "circle.lefthalf.filled"
        case .saturation: return "paintpalette.fill"
        case .vignette:   return "camera.aperture"
        case .sepia:      return "photo.artframe"
        }
    }
}

// MARK: - Filter Parameters

/// Holds every adjustable value that flows through the filter pipeline.
struct FilterParameters: Equatable {
    var selectedFilter: PhotoFilter = .original

    // CIColorControls brightness: -1.0 (black) to +1.0 (white), neutral 0
    var brightness: Float = 0.0

    // CIColorControls contrast: 0 (flat) to 4.0 (extreme), neutral 1.0
    var contrast: Float = 1.0

    // CIColorControls saturation: 0 (greyscale) to 4.0, neutral 1.0
    var saturation: Float = 1.0

    // CIVignette intensity: 0 (none) to 2.0
    var vignetteIntensity: Float = 0.8

    // CIVignette radius that controls the vignette's spread
    var vignetteRadius: Float = 1.5

    // Custom sepia blend: 0 (original) to 1.0 (full warm tone)
    var sepiaIntensity: Float = 0.8

    /// Returns sensible default intensities for a given filter so that
    /// selecting a new filter immediately shows a visible effect.
    static func defaults(for filter: PhotoFilter) -> FilterParameters {
        var p = FilterParameters()
        p.selectedFilter = filter
        switch filter {
        case .original:   break
        case .brightness: p.brightness = 0.30
        case .contrast:   p.contrast   = 1.60
        case .saturation: p.saturation = 2.00
        case .vignette:   p.vignetteIntensity = 0.80; p.vignetteRadius = 1.5
        case .sepia:      p.sepiaIntensity = 0.80
        }
        return p
    }
}

// MARK: - Orientation Conversion

/// Converts UIImage orientation to the EXIF-style CGImagePropertyOrientation
/// so that CIImage honours the original photo orientation during processing.
extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up:            self = .up
        case .upMirrored:    self = .upMirrored
        case .down:          self = .down
        case .downMirrored:  self = .downMirrored
        case .left:          self = .left
        case .leftMirrored:  self = .leftMirrored
        case .right:         self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default:    self = .up
        }
    }
}
