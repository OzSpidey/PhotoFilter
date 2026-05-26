import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Metal

/// Applies Core Image filter chains to UIImages.
///
/// Backed by a Metal-accelerated CIContext; the context is thread-safe and
/// reused across all calls. Heavy work runs on a detached Task so the main
/// actor is never blocked.
final class FilterPipeline: @unchecked Sendable {

    private let context: CIContext

    init() {
        if let device = MTLCreateSystemDefaultDevice() {
            // Bypass redundant color-space conversions for speed; we work in
            // the image's native color space throughout.
            context = CIContext(mtlDevice: device, options: [
                .workingColorSpace: NSNull(),
                .outputColorSpace:  NSNull()
            ])
        } else {
            context = CIContext()
        }
    }

    // MARK: - Public API

    /// Processes `image` through the full filter pipeline defined by `parameters`.
    func apply(parameters: FilterParameters, to image: UIImage) async -> UIImage {
        await withCheckedContinuation { continuation in
            Task.detached(priority: .userInitiated) { [self] in
                continuation.resume(returning: self.processSync(parameters: parameters, image: image))
            }
        }
    }

    /// Applies a representative preset for `filter`; used to generate thumbnail previews.
    func applyPreset(_ filter: PhotoFilter, to image: UIImage) async -> UIImage {
        await apply(parameters: FilterParameters.defaults(for: filter), to: image)
    }

    // MARK: - Synchronous Core Image Processing

    private func processSync(parameters: FilterParameters, image: UIImage) -> UIImage {
        guard var ciImage = CIImage(image: image) else { return image }

        // Bake in the UIImage orientation so downstream filters see upright pixels.
        ciImage = ciImage.oriented(CGImagePropertyOrientation(image.imageOrientation))

        let output: CIImage
        switch parameters.selectedFilter {
        case .original:
            output = ciImage
        case .brightness:
            output = applyBrightness(to: ciImage, value: parameters.brightness)
        case .contrast:
            output = applyContrast(to: ciImage, value: parameters.contrast)
        case .saturation:
            output = applySaturation(to: ciImage, value: parameters.saturation)
        case .vignette:
            output = applyVignette(to: ciImage,
                                   intensity: parameters.vignetteIntensity,
                                   radius:    parameters.vignetteRadius)
        case .sepia:
            output = applyCustomSepia(to: ciImage, intensity: parameters.sepiaIntensity)
        }

        guard let cgImage = context.createCGImage(output, from: output.extent) else { return image }
        // Orientation was baked in above; return with .up to avoid double-rotation.
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
    }

    // MARK: - Filter Implementations

    private func applyBrightness(to image: CIImage, value: Float) -> CIImage {
        let f = CIFilter.colorControls()
        f.inputImage = image
        f.brightness = value
        f.contrast   = 1.0
        f.saturation = 1.0
        return f.outputImage ?? image
    }

    private func applyContrast(to image: CIImage, value: Float) -> CIImage {
        let f = CIFilter.colorControls()
        f.inputImage = image
        f.brightness = 0.0
        f.contrast   = value
        f.saturation = 1.0
        return f.outputImage ?? image
    }

    private func applySaturation(to image: CIImage, value: Float) -> CIImage {
        let f = CIFilter.colorControls()
        f.inputImage = image
        f.brightness = 0.0
        f.contrast   = 1.0
        f.saturation = value
        return f.outputImage ?? image
    }

    private func applyVignette(to image: CIImage, intensity: Float, radius: Float) -> CIImage {
        let f = CIFilter.vignette()
        f.inputImage = image
        f.intensity  = intensity
        f.radius     = radius
        return f.outputImage ?? image
    }

    /// Two-stage custom sepia: partial desaturation followed by a hand-tuned
    /// warm CIColorMatrix tint. Produces a more cinematic result than the
    /// stock CISepiaTone filter.
    private func applyCustomSepia(to image: CIImage, intensity: Float) -> CIImage {
        // Stage 1 – desaturate proportionally to intensity
        let colorCtrl = CIFilter.colorControls()
        colorCtrl.inputImage = image
        colorCtrl.saturation = max(0, 1.0 - intensity * 0.90)
        colorCtrl.brightness = 0
        colorCtrl.contrast   = 1.0
        guard let desaturated = colorCtrl.outputImage else { return image }

        // Stage 2 – warm tint: R unmodified, G attenuated, B heavily attenuated,
        //            plus a subtle warm additive bias on R and G.
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return desaturated }
        let s = CGFloat(intensity)
        matrix.setValue(desaturated, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: 1.0,              y: 0,                  z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0,   y: 1.0 - 0.22 * s,                 z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0,                y: 0, z: 1.0 - 0.45 * s,    w: 0), forKey: "inputBVector")
        matrix.setValue(CIVector(x: 0,                y: 0,                  z: 0, w: 1), forKey: "inputAVector")
        matrix.setValue(CIVector(x: 0.08 * s, y: 0.04 * s,                  z: 0, w: 0), forKey: "inputBiasVector")
        return matrix.outputImage ?? desaturated
    }
}
